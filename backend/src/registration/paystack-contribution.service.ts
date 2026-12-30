import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  ServiceUnavailableException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';

import { DatabaseService } from '../database/database.service';
import { InitiateSocietyPaymentDto } from './dto/initiate-society-payment.dto';
import { PaystackPaymentService } from './paystack-payment.service';
import {
  getPaystackContributionCallbackUrl,
  getPaystackEnvironment,
} from './paystack-contribution-config';
import {
  PaystackApiRejectionError,
  PaystackContributionGatewayService,
  PaystackSubaccountOutcomeUnknownError,
} from './paystack-contribution-gateway.service';
import { RegistrationService } from './registration.service';
import { SocietyPaymentsService } from './society-payments.service';
import { SocietySubscriptionService } from './society-subscription.service';

interface ContributionRow {
  contribution_id: string;
  period_start: string;
  amount_remaining: string;
}

interface PaystackAttemptRow {
  payment_attempt_id: string;
  external_reference: string;
  amount: string;
  status: string;
  provider_environment: 'test' | 'live';
  provider_request_id: string | null;
}

@Injectable()
export class PaystackContributionService {
  private readonly logger = new Logger(PaystackContributionService.name);

  constructor(
    private readonly database: DatabaseService,
    private readonly registrations: RegistrationService,
    private readonly gateway: PaystackContributionGatewayService,
    private readonly paystack: PaystackPaymentService,
    private readonly societyPayments: SocietyPaymentsService,
    private readonly societySubscriptions: SocietySubscriptionService,
  ) {}

  async getSubaccountDetails(
    sessionToken: string | undefined,
    societyId: string,
  ): Promise<Record<string, unknown>> {
    await this.registrations.requirePlatformAdmin(sessionToken);
    const environment = getPaystackEnvironment();
    const result = await this.database.query<{
      society_name: string;
      society_code: string;
      bank_name: string | null;
      account_name: string | null;
      account_number: string | null;
      branch_code: string | null;
      subaccount_status: string | null;
    }>(
      `SELECT society.display_name AS society_name,
              society.society_code,
              account.bank_name,
              account.account_name,
              account.account_number,
              account.branch_code,
              subaccount.status AS subaccount_status
         FROM funeral_spaces.society society
         LEFT JOIN funeral_spaces.society_payment_account account
           ON account.society_id = society.society_id
         LEFT JOIN funeral_spaces.society_paystack_subaccount subaccount
           ON subaccount.society_id = society.society_id
          AND subaccount.provider_environment = $2
        WHERE society.society_id = $1`,
      [societyId, environment],
    );
    const society = result.rows[0];
    if (!society) throw new NotFoundException('Society not found.');

    return {
      society_name: society.society_name,
      environment,
      status: society.subaccount_status ?? 'not_configured',
      bank_account:
        society.bank_name &&
        society.account_name &&
        society.account_number
          ? {
              bank_name: society.bank_name,
              account_name: society.account_name,
              account_number: society.account_number,
              branch_code: society.branch_code,
            }
          : null,
    };
  }

  async provisionSubaccount(
    sessionToken: string | undefined,
    societyId: string,
    confirmBankAccount: boolean,
  ): Promise<Record<string, unknown>> {
    if (!confirmBankAccount) {
      throw new BadRequestException(
        'Confirm that the Society bank account details are correct before provisioning.',
      );
    }

    const admin = await this.registrations.requirePlatformAdmin(sessionToken);
    const environment = this.gateway.getEnvironment();
    const societyResult = await this.database.query<{
      society_name: string;
      society_code: string;
      bank_name: string | null;
      account_name: string | null;
      account_number: string | null;
    }>(
      `SELECT society.display_name AS society_name,
              society.society_code,
              account.bank_name,
              account.account_name,
              account.account_number
         FROM funeral_spaces.society society
         LEFT JOIN funeral_spaces.society_payment_account account
           ON account.society_id = society.society_id
        WHERE society.society_id = $1`,
      [societyId],
    );
    const society = societyResult.rows[0];
    if (!society) throw new NotFoundException('Society not found.');
    if (!society.bank_name || !society.account_name || !society.account_number) {
      throw new ConflictException(
        'Add the Society receiving bank details before provisioning Paystack.',
      );
    }
    const claim = await this.database.transaction(async (client) => {
      const inserted = await client.query(
        `INSERT INTO funeral_spaces.society_paystack_subaccount
            (society_id, provider_environment, status, updated_by_user_id)
         VALUES ($1, $2, 'provisioning', $3)
         ON CONFLICT (society_id, provider_environment) DO NOTHING
         RETURNING society_id`,
        [societyId, environment, admin.user_id],
      );
      if (!inserted.rowCount) {
        const current = await client.query<{
          status: string;
          provider_subaccount_code: string | null;
        }>(
          `SELECT status, provider_subaccount_code
             FROM funeral_spaces.society_paystack_subaccount
            WHERE society_id = $1 AND provider_environment = $2
            FOR UPDATE`,
          [societyId, environment],
        );
        const subaccount = current.rows[0];
        if (subaccount.status === 'active' || subaccount.status === 'pending') {
          return {
            status: subaccount.status,
            alreadyConfigured: true,
          };
        }
        if (subaccount.status === 'provisioning') {
          throw new ConflictException(
            'Paystack subaccount creation is already in progress or needs manual reconciliation.',
          );
        }
        await client.query(
          `UPDATE funeral_spaces.society_paystack_subaccount
              SET status = 'provisioning',
                  provider_subaccount_code = NULL,
                  provisioned_at = NULL,
                  updated_by_user_id = $3,
                  updated_at = now()
            WHERE society_id = $1 AND provider_environment = $2`,
          [societyId, environment, admin.user_id],
        );
      }

      await client.query(
        `INSERT INTO funeral_spaces.society_paystack_subaccount_audit
            (society_id, provider_environment, actor_user_id, action, outcome)
         VALUES ($1, $2, $3, 'provision_started', 'provisioning')`,
        [societyId, environment, admin.user_id],
      );
      return { status: 'provisioning', alreadyConfigured: false };
    });

    if (claim.alreadyConfigured) {
      return { status: claim.status, environment };
    }

    let bankCode: string;
    try {
      bankCode = await this.gateway.findSettlementBankCode(society.bank_name);
    } catch (error) {
      await this.recordProvisioningFailure(
        societyId,
        environment,
        admin.user_id,
      );
      throw error;
    }

    let created: { code: string; active: boolean };
    try {
      created = await this.gateway.createSubaccount({
        accountNumber: society.account_number,
        bankCode,
        businessName: society.society_name,
        societyCode: society.society_code,
      });
    } catch (error) {
      if (error instanceof PaystackSubaccountOutcomeUnknownError) {
        this.logger.error(
          `Paystack subaccount creation outcome is unknown for Society ${societyId}; automatic retry is blocked to prevent duplicate subaccounts.`,
        );
        throw new ServiceUnavailableException(
          'Paystack did not confirm whether it created the subaccount. Contact the platform administrator to reconcile it before retrying.',
        );
      }
      if (error instanceof PaystackApiRejectionError) {
        await this.recordProvisioningFailure(
          societyId,
          environment,
          admin.user_id,
        );
      }
      throw error;
    }

    const status = created.active ? 'active' : 'pending';
    await this.database.transaction(async (client) => {
      await client.query(
        `UPDATE funeral_spaces.society_paystack_subaccount
            SET provider_subaccount_code = $3,
                status = $4,
                provisioned_at = now(),
                updated_by_user_id = $5,
                updated_at = now()
          WHERE society_id = $1
            AND provider_environment = $2
            AND status = 'provisioning'`,
        [societyId, environment, created.code, status, admin.user_id],
      );
      await client.query(
        `INSERT INTO funeral_spaces.society_paystack_subaccount_audit
            (society_id, provider_environment, actor_user_id, action, outcome,
             provider_subaccount_code)
         VALUES ($1, $2, $3, 'provisioned', $4, $5)`,
        [societyId, environment, admin.user_id, status, created.code],
      );
    });
    return { status, environment };
  }

  async initiatePayment(
    spaceId: string,
    sessionToken: string | undefined,
    input: InitiateSocietyPaymentDto,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    if (!access.member_id) {
      throw new ForbiddenException(
        'An active Society member account is required to make a payment.',
      );
    }
    const environment = this.gateway.getEnvironment();
    const callbackUrl = getPaystackContributionCallbackUrl();
    if (!callbackUrl) {
      throw new ServiceUnavailableException(
        'The HTTPS Paystack callback URL is not configured correctly.',
      );
    }

    const [contributionResult, accountResult, emailResult] = await Promise.all([
      this.database.query<ContributionRow>(
        `SELECT contribution_id,
                period_start::text AS period_start,
                (amount_due - amount_paid)::text AS amount_remaining
           FROM funeral_spaces.society_contribution
          WHERE contribution_id = $1
            AND society_id = $2
            AND member_id = $3
            AND status <> 'waived'
            AND amount_paid < amount_due`,
        [input.contributionId, access.society_id, access.member_id],
      ),
      this.database.query<{ provider_subaccount_code: string | null }>(
        `SELECT subaccount.provider_subaccount_code
           FROM funeral_spaces.society_paystack_subaccount subaccount
          WHERE subaccount.society_id = $1
            AND subaccount.provider_environment = $2
            AND subaccount.status = 'active'`,
        [access.society_id, environment],
      ),
      this.database.query<{ contact_value: string }>(
        `SELECT contact_value
           FROM funeral_spaces.user_contact
          WHERE user_id = $1
            AND contact_type = 'email'
            AND is_verified
          ORDER BY is_primary DESC, verified_at DESC
          LIMIT 1`,
        [access.user_id],
      ),
    ]);

    const contribution = contributionResult.rows[0];
    if (!contribution) {
      throw new NotFoundException(
        'An outstanding contribution period was not found.',
      );
    }
    const amountMinor = amountToMinor(contribution.amount_remaining);
    if (amountMinor <= 0) {
      throw new ConflictException(
        'This contribution has no outstanding balance.',
      );
    }
    const subaccountCode =
      accountResult.rows[0]?.provider_subaccount_code;
    if (!subaccountCode) {
      throw new ServiceUnavailableException(
        'Paystack has not been enabled for this Society yet. Contact the Society administrator.',
      );
    }
    const customerEmail = emailResult.rows[0]?.contact_value;
    if (!customerEmail) {
      throw new ConflictException(
        'A verified email address is required for Paystack checkout. Add and verify an email in your profile first.',
      );
    }

    const reference = randomUUID();
    let attemptId: string;
    try {
      const inserted = await this.database.query<{
        payment_attempt_id: string;
      }>(
        `INSERT INTO funeral_spaces.society_payment_attempt
            (society_id, member_id, contribution_id, provider,
             provider_environment, external_reference, amount)
         VALUES ($1, $2, $3, 'paystack', $4, $5, $6)
         RETURNING payment_attempt_id`,
        [
          access.society_id,
          access.member_id,
          input.contributionId,
          environment,
          reference,
          minorToAmount(amountMinor),
        ],
      );
      attemptId = inserted.rows[0].payment_attempt_id;
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'A payment request for this contribution is already in progress.',
        );
      }
      throw error;
    }

    try {
      const checkout = await this.gateway.initializeContribution({
        amountMinor,
        callbackUrl,
        customerEmail,
        contributionId: input.contributionId,
        memberId: access.member_id,
        reference,
        societyId: access.society_id,
        subaccountCode,
      });
      await this.database.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET provider_status = 'initialized',
                payment_url = $2,
                status = 'pending',
                updated_at = now()
          WHERE payment_attempt_id = $1`,
        [attemptId, checkout.authorizationUrl],
      );
      return {
        payment_attempt_id: attemptId,
        payment_url: checkout.authorizationUrl,
        amount: minorToAmount(amountMinor),
        period_start: contribution.period_start,
        status: 'pending',
      };
    } catch (error) {
      await this.database.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET status = 'failed',
                provider_status = 'request_failed',
                updated_at = now()
          WHERE payment_attempt_id = $1
            AND status IN ('initiating', 'pending')`,
        [attemptId],
      );
      throw error;
    }
  }

  async refreshPaymentStatus(
    spaceId: string,
    paymentAttemptId: string,
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    if (!access.member_id) {
      throw new ForbiddenException(
        'An active Society member account is required to check this payment.',
      );
    }
    const result = await this.database.query<PaystackAttemptRow>(
      `SELECT payment_attempt_id, external_reference::text,
              amount::text AS amount, status::text AS status,
              provider_environment, provider_request_id
         FROM funeral_spaces.society_payment_attempt
        WHERE payment_attempt_id = $1
          AND society_id = $2
          AND member_id = $3
          AND provider = 'paystack'`,
      [paymentAttemptId, access.society_id, access.member_id],
    );
    const attempt = result.rows[0];
    if (!attempt) throw new NotFoundException('Paystack payment request not found.');
    return this.verifyAttempt(attempt);
  }

  async handleWebhook(
    rawBody: Buffer,
    signature: string,
  ): Promise<{ status: string }> {
    this.paystack.verifyWebhook(rawBody, signature);
    const event = parseJson(rawBody);
    const data = isRecord(event.data) ? event.data : null;
    const reference = data?.reference;
    if (typeof reference === 'string' && isUuid(reference)) {
      const result = await this.database.query<PaystackAttemptRow>(
        `SELECT payment_attempt_id, external_reference::text,
                amount::text AS amount, status::text AS status,
                provider_environment, provider_request_id
           FROM funeral_spaces.society_payment_attempt
          WHERE external_reference = $1
            AND provider = 'paystack'`,
        [reference],
      );
      if (result.rows[0]) {
        await this.verifyAttempt(result.rows[0]);
        return { status: 'processed' };
      }
    }

    return this.societySubscriptions.handleWebhook(rawBody, signature);
  }

  async verifyCallback(reference?: string): Promise<{ status: string }> {
    if (!reference || !isUuid(reference)) {
      throw new BadRequestException('The Paystack payment reference is invalid.');
    }
    const result = await this.database.query<PaystackAttemptRow>(
      `SELECT payment_attempt_id, external_reference::text,
              amount::text AS amount, status::text AS status,
              provider_environment, provider_request_id
         FROM funeral_spaces.society_payment_attempt
        WHERE external_reference = $1
          AND provider = 'paystack'`,
      [reference],
    );
    const attempt = result.rows[0];
    if (!attempt) throw new NotFoundException('Paystack payment was not found.');
    const status = await this.verifyAttempt(attempt);
    return { status: String(status.status) };
  }

  private async verifyAttempt(
    attempt: PaystackAttemptRow,
  ): Promise<Record<string, unknown>> {
    if (attempt.status === 'received' || attempt.status === 'received_unapplied') {
      return { status: attempt.status };
    }
    const environment = this.gateway.getEnvironment();
    if (attempt.provider_environment !== environment) {
      throw new ServiceUnavailableException(
        'This payment was created in a different Paystack environment. Verify it using the matching test or live credentials.',
      );
    }

    const transaction = await this.paystack.verifyTransaction(
      attempt.external_reference,
    );
    if (
      transaction.reference !== attempt.external_reference ||
      transaction.currency !== 'ZAR' ||
      typeof transaction.amount !== 'number' ||
      transaction.amount !== amountToMinor(attempt.amount)
    ) {
      throw new BadRequestException(
        'Paystack verification does not match the stored contribution payment.',
      );
    }
    const transactionId = String(transaction.id);
    const providerStatus = String(transaction.status);
    if (providerStatus === 'success') {
      const result =
        await this.societyPayments.recordVerifiedPaystackSuccess({
          paymentAttemptId: attempt.payment_attempt_id,
          providerRequestId: transactionId,
          providerStatus,
          amountMinor: transaction.amount as number,
        });
      return { ...result, provider_status: providerStatus };
    }

    if (!['failed', 'abandoned', 'ongoing', 'pending'].includes(providerStatus)) {
      throw new BadRequestException(
        'Paystack returned an unsupported transaction status.',
      );
    }
    const status = ['failed', 'abandoned'].includes(providerStatus)
      ? 'failed'
      : 'pending';
    await this.database.transaction(async (client) => {
      const current = await client.query<{
        provider_request_id: string | null;
        status: string;
      }>(
        `SELECT provider_request_id, status::text AS status
           FROM funeral_spaces.society_payment_attempt
          WHERE payment_attempt_id = $1
            AND provider = 'paystack'
          FOR UPDATE`,
        [attempt.payment_attempt_id],
      );
      const lockedAttempt = current.rows[0];
      if (!lockedAttempt) {
        throw new NotFoundException('Paystack payment request not found.');
      }
      if (
        lockedAttempt.provider_request_id &&
        lockedAttempt.provider_request_id !== transactionId
      ) {
        throw new BadRequestException(
          'Paystack transaction ID does not match the stored payment.',
        );
      }
      if (
        lockedAttempt.status === 'received' ||
        lockedAttempt.status === 'received_unapplied'
      ) {
        return;
      }
      await client.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET provider_request_id = coalesce(provider_request_id, $2),
                provider_status = $3,
                status = $4,
                updated_at = now()
          WHERE payment_attempt_id = $1`,
        [attempt.payment_attempt_id, transactionId, providerStatus, status],
      );
    });
    return { status, provider_status: providerStatus };
  }

  private async recordProvisioningFailure(
    societyId: string,
    environment: 'test' | 'live',
    actorUserId: string,
  ): Promise<void> {
    await this.database.transaction(async (client) => {
      await client.query(
        `UPDATE funeral_spaces.society_paystack_subaccount
            SET status = 'failed',
                updated_by_user_id = $3,
                updated_at = now()
          WHERE society_id = $1
            AND provider_environment = $2
            AND status = 'provisioning'`,
        [societyId, environment, actorUserId],
      );
      await client.query(
        `INSERT INTO funeral_spaces.society_paystack_subaccount_audit
            (society_id, provider_environment, actor_user_id, action, outcome)
         VALUES ($1, $2, $3, 'provision_failed', 'failed')`,
        [societyId, environment, actorUserId],
      );
    });
  }
}

function amountToMinor(amount: string | number): number {
  const normalized = String(amount).trim();
  if (!/^\d+(?:\.\d{1,2})?$/.test(normalized)) {
    throw new BadRequestException('Payment amount is invalid.');
  }
  const [whole, fraction = ''] = normalized.split('.');
  return Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
}

function minorToAmount(amountMinor: number): number {
  return amountMinor / 100;
}

function parseJson(rawBody: Buffer): Record<string, unknown> {
  try {
    const parsed: unknown = JSON.parse(rawBody.toString('utf8'));
    return isRecord(parsed) ? parsed : {};
  } catch {
    return {};
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isUuid(value: string): boolean {
  return /^[\da-f]{8}-[\da-f]{4}-[1-8][\da-f]{3}-[89ab][\da-f]{3}-[\da-f]{12}$/i.test(
    value,
  );
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error !== null &&
    typeof error === 'object' &&
    'code' in error &&
    (error as { code?: string }).code === '23505'
  );
}
