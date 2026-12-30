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
import type { PoolClient } from 'pg';

import { DatabaseService } from '../database/database.service';
import { InitiateSocietyPaymentDto } from './dto/initiate-society-payment.dto';
import { ReviewSocietyPaymentProofDto } from './dto/review-society-payment-proof.dto';
import { SubmitSocietyPaymentProofDto } from './dto/submit-society-payment-proof.dto';
import { UpdateSocietyPaymentAccountDto } from './dto/update-society-payment-account.dto';
import { RegistrationService, SocietyAccessRow } from './registration.service';
import { StitchPaymentService } from './stitch-payment.service';
import {
  getPaystackEnvironment,
  isPaystackContributionReady,
} from './paystack-contribution-config';

interface PaymentContributionRow {
  contribution_id: string;
  period_start: string;
  due_date: string;
  amount_due: string;
  amount_paid: string;
  amount_remaining: string;
  status: string;
}

@Injectable()
export class SocietyPaymentsService {
  private readonly logger = new Logger(SocietyPaymentsService.name);

  constructor(
    private readonly database: DatabaseService,
    private readonly registrations: RegistrationService,
    private readonly stitch: StitchPaymentService,
  ) {}

  async getPaymentDetails(
    spaceId: string,
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    const [account, fee, contribution] = await Promise.all([
      this.database.query<{
        bank_name: string;
        account_name: string;
        account_number: string;
        branch_code: string | null;
        stitch_merchant_id: string | null;
        paystack_subaccount_code: string | null;
      }>(
        `SELECT account.bank_name, account.account_name, account.account_number,
                account.branch_code, account.stitch_merchant_id,
                subaccount.provider_subaccount_code AS paystack_subaccount_code
           FROM funeral_spaces.society_payment_account account
           LEFT JOIN funeral_spaces.society_paystack_subaccount subaccount
             ON subaccount.society_id = account.society_id
            AND subaccount.provider_environment = $2
            AND subaccount.status = 'active'
          WHERE account.society_id = $1`,
        [access.society_id, getPaystackEnvironment()],
      ),
      this.database.query<{ monthly_contribution_amount: string | null }>(
        `SELECT monthly_contribution_amount::text
           FROM funeral_spaces.society_fee_schedule
          WHERE society_id = $1 AND effective_to IS NULL`,
        [access.society_id],
      ),
      access.member_id
        ? this.database.query<PaymentContributionRow>(
            `SELECT contribution_id,
                    period_start::text AS period_start,
                    due_date::text AS due_date,
                    amount_due::text AS amount_due,
                    amount_paid::text AS amount_paid,
                    (amount_due - amount_paid)::text AS amount_remaining,
                    status::text AS status
               FROM funeral_spaces.society_contribution
              WHERE society_id = $1
                AND member_id = $2
                AND status <> 'waived'
                AND amount_paid < amount_due
              ORDER BY due_date, period_start
              LIMIT 1`,
            [access.society_id, access.member_id],
          )
        : Promise.resolve({ rows: [] as PaymentContributionRow[] }),
    ]);

    const paymentAccount = account.rows[0];
    return {
      society: {
        society_name: access.society_name,
        space_name: access.space_name,
      },
      bank_account: paymentAccount
        ? {
            bank_name: paymentAccount.bank_name,
            account_name: paymentAccount.account_name,
            account_number: paymentAccount.account_number,
            branch_code: paymentAccount.branch_code,
          }
        : null,
      monthly_contribution: fee.rows[0]?.monthly_contribution_amount ?? null,
      next_contribution: contribution.rows[0] ?? null,
      can_manage_payment_account: this.canManagePayments(access),
      can_review_payment_proofs: this.canManagePayments(access),
      stitch_available: this.isStitchConfigured(
        paymentAccount?.stitch_merchant_id,
      ),
      paystack_available: isPaystackContributionReady(
        paymentAccount?.paystack_subaccount_code,
      ),
    };
  }

  async updatePaymentAccount(
    spaceId: string,
    sessionToken: string | undefined,
    input: UpdateSocietyPaymentAccountDto,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    this.requirePaymentManager(access);

    const bankName = input.bankName.trim();
    const accountName = input.accountName.trim();
    const accountNumber = input.accountNumber.trim();
    const branchCode = input.branchCode?.trim() || null;

    return this.database.transaction(async (client) => {
      const current = await client.query<{
        bank_name: string;
        account_name: string;
        account_number: string;
        branch_code: string | null;
      }>(
        `SELECT bank_name, account_name, account_number, branch_code
           FROM funeral_spaces.society_payment_account
          WHERE society_id = $1
          FOR UPDATE`,
        [access.society_id],
      );
      const previous = current.rows[0];
      const changedFields = [
        ['bank_name', previous?.bank_name, bankName],
        ['account_name', previous?.account_name, accountName],
        ['account_number', previous?.account_number, accountNumber],
        ['branch_code', previous?.branch_code, branchCode],
      ]
        .filter(([, oldValue, newValue]) => oldValue !== newValue)
        .map(([field]) => field as string);

      await client.query(
        `INSERT INTO funeral_spaces.society_payment_account
            (society_id, bank_name, account_name, account_number, branch_code,
             updated_by_user_id, updated_at)
         VALUES ($1, $2, $3, $4, $5, $6, now())
         ON CONFLICT (society_id) DO UPDATE
           SET bank_name = EXCLUDED.bank_name,
               account_name = EXCLUDED.account_name,
               account_number = EXCLUDED.account_number,
               branch_code = EXCLUDED.branch_code,
               updated_by_user_id = EXCLUDED.updated_by_user_id,
               updated_at = now()`,
        [
          access.society_id,
          bankName,
          accountName,
          accountNumber,
          branchCode,
          access.user_id,
        ],
      );
      if (changedFields.length > 0) {
        await client.query(
          `INSERT INTO funeral_spaces.society_payment_account_audit
              (society_id, changed_by_user_id, changed_fields)
           VALUES ($1, $2, $3)`,
          [access.society_id, access.user_id, changedFields],
        );
        const deactivated = await client.query<{
          provider_environment: string;
          provider_subaccount_code: string;
        }>(
          `UPDATE funeral_spaces.society_paystack_subaccount
              SET status = 'inactive',
                  updated_by_user_id = $2,
                  updated_at = now()
            WHERE society_id = $1
              AND status IN ('active', 'pending')
          RETURNING provider_environment, provider_subaccount_code`,
          [access.society_id, access.user_id],
        );
        for (const subaccount of deactivated.rows) {
          await client.query(
            `INSERT INTO funeral_spaces.society_paystack_subaccount_audit
                (society_id, provider_environment, actor_user_id, action,
                 outcome, provider_subaccount_code)
             VALUES ($1, $2, $3, 'bank_details_changed', 'inactive', $4)`,
            [
              access.society_id,
              subaccount.provider_environment,
              access.user_id,
              subaccount.provider_subaccount_code,
            ],
          );
        }
      }

      return {
        bank_account: {
          bank_name: bankName,
          account_name: accountName,
          account_number: accountNumber,
          branch_code: branchCode,
        },
      };
    });
  }

  async submitPaymentProof(
    spaceId: string,
    sessionToken: string | undefined,
    input: SubmitSocietyPaymentProofDto,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    const memberId = this.requireMember(access);
    const image = decodeImage(input.imageBase64, input.imageMimeType);
    const amountCents = amountToCents(input.amount);
    if (amountCents <= 0) {
      throw new BadRequestException('Enter a payment amount greater than zero.');
    }

    const account = await this.database.query(
      `SELECT 1 FROM funeral_spaces.society_payment_account WHERE society_id = $1`,
      [access.society_id],
    );
    if (!account.rowCount) {
      throw new ConflictException(
        'The Society has not added its receiving bank details yet.',
      );
    }

    const contribution = await this.getContribution(
      access.society_id,
      memberId,
      input.contributionId,
    );
    if (amountCents > amountToCents(contribution.amount_remaining)) {
      throw new BadRequestException(
        'The submitted amount exceeds the outstanding contribution balance.',
      );
    }

    try {
      const result = await this.database.query<{ payment_proof_id: string }>(
        `INSERT INTO funeral_spaces.society_payment_proof
            (society_id, member_id, contribution_id, amount, image_data, image_mime_type)
         VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING payment_proof_id`,
        [
          access.society_id,
          memberId,
          input.contributionId,
          centsToAmount(amountCents),
          image,
          input.imageMimeType,
        ],
      );
      return {
        status: 'pending_review',
        payment_proof_id: result.rows[0].payment_proof_id,
      };
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'A proof for this contribution is already awaiting review.',
        );
      }
      throw error;
    }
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
    const memberId = this.requireMember(access);
    const contribution = await this.getContribution(
      access.society_id,
      memberId,
      input.contributionId,
    );
    const amountCents = amountToCents(contribution.amount_remaining);
    if (amountCents <= 0) {
      throw new ConflictException(
        'This contribution has no outstanding balance.',
      );
    }

    const paymentAccount = await this.database.query<{
      society_code: string;
      stitch_merchant_id: string | null;
    }>(
      `SELECT society.society_code, account.stitch_merchant_id
         FROM funeral_spaces.society
         LEFT JOIN funeral_spaces.society_payment_account account USING (society_id)
        WHERE society.society_id = $1`,
      [access.society_id],
    );
    const merchantId = paymentAccount.rows[0]?.stitch_merchant_id;
    if (!merchantId) {
      throw new ServiceUnavailableException(
        'Stitch payments are not enabled for this Society yet.',
      );
    }
    if (!this.isStitchConfigured(merchantId)) {
      throw new ServiceUnavailableException(
        'Stitch test or merchant setup is not complete yet.',
      );
    }

    const externalReference = randomUUID();
    let attemptId: string;
    try {
      const inserted = await this.database.query<{ payment_attempt_id: string }>(
        `INSERT INTO funeral_spaces.society_payment_attempt
            (society_id, member_id, contribution_id, external_reference, amount)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING payment_attempt_id`,
        [
          access.society_id,
          memberId,
          input.contributionId,
          externalReference,
          centsToAmount(amountCents),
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
      const result = await this.stitch.createPaymentRequest({
        amount: centsToAmount(amountCents),
        beneficiaryReference: paymentAccount.rows[0].society_code
          .replace(/[^a-zA-Z0-9]/g, '')
          .slice(0, 20),
        externalReference,
        merchantId,
        payerReference: `FS${externalReference.replace(/-/g, '').slice(0, 10)}`,
      });
      await this.database.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET provider_request_id = $2,
                payment_url = $3,
                provider_status = 'PaymentInitiationRequestPending',
                status = CASE
                  WHEN status IN ('received', 'received_unapplied') THEN status
                  ELSE 'pending'::funeral_spaces.society_payment_status
                END,
                updated_at = now()
          WHERE payment_attempt_id = $1`,
        [attemptId, result.paymentRequestId, result.paymentUrl],
      );
      return {
        payment_attempt_id: attemptId,
        payment_url: result.paymentUrl,
        amount: centsToAmount(amountCents),
        period_start: contribution.period_start,
        status: 'pending',
      };
    } catch (error) {
      await this.database.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET             status = CASE
              WHEN status IN ('received', 'received_unapplied') THEN status
              ELSE 'failed'::funeral_spaces.society_payment_status
            END,
                provider_status = 'request_failed',
                updated_at = now()
          WHERE payment_attempt_id = $1`,
        [attemptId],
      );
      throw error;
    }
  }

  async getPaymentStatus(
    spaceId: string,
    paymentAttemptId: string,
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    const memberId = this.requireMember(access);
    const result = await this.database.query(
      `SELECT attempt.payment_attempt_id, attempt.amount::text AS amount,
              attempt.status::text AS status, attempt.provider_status,
              contribution.period_start::text AS period_start
         FROM funeral_spaces.society_payment_attempt attempt
         JOIN funeral_spaces.society_contribution contribution
           ON contribution.contribution_id = attempt.contribution_id
        WHERE attempt.payment_attempt_id = $1
          AND attempt.society_id = $2
          AND attempt.member_id = $3`,
      [paymentAttemptId, access.society_id, memberId],
    );
    if (!result.rows[0]) {
      throw new NotFoundException('Payment request not found.');
    }
    return result.rows[0];
  }

  async recordVerifiedPaystackSuccess(input: {
    paymentAttemptId: string;
    providerRequestId: string;
    providerStatus: string;
    amountMinor: number;
  }): Promise<{ status: string }> {
    return this.database.transaction(async (client) => {
      const result = await client.query<{
        payment_attempt_id: string;
        contribution_id: string;
        society_id: string;
        member_id: string;
        amount: string;
        status: string;
        provider: string;
        provider_request_id: string | null;
      }>(
        `SELECT payment_attempt_id, contribution_id, society_id, member_id,
                amount::text AS amount, status::text AS status, provider,
                provider_request_id
           FROM funeral_spaces.society_payment_attempt
          WHERE payment_attempt_id = $1
            AND provider = 'paystack'
          FOR UPDATE`,
        [input.paymentAttemptId],
      );
      const attempt = result.rows[0];
      if (!attempt) {
        throw new NotFoundException('Paystack payment request was not found.');
      }
      if (amountToCents(attempt.amount) !== input.amountMinor) {
        throw new BadRequestException(
          'Paystack payment amount does not match the stored request.',
        );
      }
      if (
        attempt.provider_request_id &&
        attempt.provider_request_id !== input.providerRequestId
      ) {
        throw new BadRequestException(
          'Paystack transaction ID does not match the stored request.',
        );
      }
      if (
        attempt.status === 'received' ||
        attempt.status === 'received_unapplied'
      ) {
        return { status: attempt.status };
      }
      return this.recordSuccessfulPayment(client, {
        attempt,
        providerRequestId: input.providerRequestId,
        providerStatus: input.providerStatus,
        amountCents: input.amountMinor,
      });
    });
  }

  async listPendingProofs(
    spaceId: string,
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>[]> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    this.requirePaymentManager(access);
    const result = await this.database.query(
      `SELECT proof.payment_proof_id, proof.amount::text AS amount,
              proof.image_mime_type, proof.submitted_at::text AS submitted_at,
              member.member_number, member.given_name, member.surname,
              contribution.period_start::text AS period_start,
              contribution.amount_due::text AS amount_due,
              contribution.amount_paid::text AS amount_paid
         FROM funeral_spaces.society_payment_proof proof
         JOIN funeral_spaces.society_member member
           ON member.member_id = proof.member_id
          AND member.society_id = proof.society_id
         JOIN funeral_spaces.society_contribution contribution
           ON contribution.contribution_id = proof.contribution_id
        WHERE proof.society_id = $1
          AND proof.status = 'pending_review'
        ORDER BY proof.submitted_at`,
      [access.society_id],
    );
    return result.rows;
  }

  async getPaymentProofImage(
    spaceId: string,
    paymentProofId: string,
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    this.requirePaymentManager(access);
    const result = await this.database.query<{
      image_data: Buffer;
      image_mime_type: string;
    }>(
      `SELECT image_data, image_mime_type
         FROM funeral_spaces.society_payment_proof
        WHERE payment_proof_id = $1
          AND society_id = $2
          AND status = 'pending_review'`,
      [paymentProofId, access.society_id],
    );
    const proof = result.rows[0];
    if (!proof) throw new NotFoundException('Pending payment proof not found.');
    return {
      image_base64: proof.image_data.toString('base64'),
      image_mime_type: proof.image_mime_type,
    };
  }

  async reviewPaymentProof(
    spaceId: string,
    paymentProofId: string,
    sessionToken: string | undefined,
    input: ReviewSocietyPaymentProofDto,
  ): Promise<{ status: string }> {
    const access = await this.registrations.getSocietyAccessForPayments(
      spaceId,
      sessionToken,
    );
    this.requirePaymentManager(access);

    return this.database.transaction(async (client) => {
      const proofResult = await client.query<{
        contribution_id: string;
        member_id: string;
        amount: string;
        status: string;
      }>(
        `SELECT contribution_id, member_id, amount::text AS amount, status::text AS status
           FROM funeral_spaces.society_payment_proof
          WHERE payment_proof_id = $1 AND society_id = $2
          FOR UPDATE`,
        [paymentProofId, access.society_id],
      );
      const proof = proofResult.rows[0];
      if (!proof) throw new NotFoundException('Payment proof not found.');
      if (proof.status !== 'pending_review') {
        throw new ConflictException('This payment proof has already been reviewed.');
      }

      if (input.decision === 'reject') {
        await client.query(
          `UPDATE funeral_spaces.society_payment_proof
              SET status = 'rejected', decided_at = now(),
                  decided_by_user_id = $2, decision_note = $3
            WHERE payment_proof_id = $1`,
          [paymentProofId, access.user_id, input.note?.trim() || null],
        );
        return { status: 'rejected' };
      }

      const contributionResult = await client.query<{
        amount_due: string;
        amount_paid: string;
      }>(
        `SELECT amount_due::text, amount_paid::text
           FROM funeral_spaces.society_contribution
          WHERE contribution_id = $1
          FOR UPDATE`,
        [proof.contribution_id],
      );
      const contribution = contributionResult.rows[0];
      const remainingCents =
        amountToCents(contribution.amount_due) -
        amountToCents(contribution.amount_paid);
      const proofCents = amountToCents(proof.amount);
      if (proofCents > remainingCents) {
        throw new ConflictException(
          'The contribution balance changed. Review the current balance before accepting this proof.',
        );
      }

      await client.query(
        `UPDATE funeral_spaces.society_contribution
            SET amount_paid = amount_paid + $2,
                status = CASE
                  WHEN amount_paid + $2 >= amount_due THEN 'paid'::funeral_spaces.society_contribution_status
                  ELSE 'partial'::funeral_spaces.society_contribution_status
                END,
                paid_at = now()
          WHERE contribution_id = $1`,
        [proof.contribution_id, centsToAmount(proofCents)],
      );
      await client.query(
        `UPDATE funeral_spaces.society_payment_proof
            SET status = 'approved', decided_at = now(),
                decided_by_user_id = $2, decision_note = $3
          WHERE payment_proof_id = $1`,
        [paymentProofId, access.user_id, input.note?.trim() || null],
      );
      return { status: 'approved' };
    });
  }

  async handleStitchWebhook(
    rawBody: Buffer,
    headers: {
      'svix-id': string;
      'svix-signature': string;
      'svix-timestamp': string;
    },
  ): Promise<{ status: string }> {
    const event = this.stitch.verifyWebhook(rawBody, headers);
    if (event.type !== 'payment.confirmation') {
      return { status: 'ignored' };
    }

    const data = asRecord(event.data);
    const client = asRecord(data?.client);
    const requests = asRecord(client?.paymentInitiationRequests);
    const payment = asRecord(requests?.node);
    const confirmation = asRecord(payment?.paymentConfirmation);
    const externalReference = payment?.externalReference;
    const providerRequestId = payment?.id;
    const status = confirmation?.__typename;
    const amount = asRecord(payment?.amount);
    const currency = amount?.currency ?? payment?.currency;
    const quantity = amount?.quantity ?? payment?.quantity;
    const providerEventId = headers['svix-id'];

    if (
      typeof externalReference !== 'string' ||
      typeof providerRequestId !== 'string' ||
      typeof status !== 'string' ||
      typeof quantity !== 'string' && typeof quantity !== 'number' ||
      currency !== 'ZAR'
    ) {
      throw new BadRequestException('Stitch payment confirmation is malformed.');
    }
    if (status !== 'PaymentReceived' && status !== 'PaymentUnsettled') {
      return { status: 'ignored' };
    }
    const amountCents = amountToCents(quantity);
    if (amountCents <= 0) {
      throw new BadRequestException('Stitch payment amount is invalid.');
    }

    return this.database.transaction(async (clientConnection) => {
      const attemptResult = await clientConnection.query<{
        payment_attempt_id: string;
        contribution_id: string;
        society_id: string;
        member_id: string;
        amount: string;
        status: string;
        provider: string;
        provider_request_id: string | null;
      }>(
        `SELECT payment_attempt_id, contribution_id, society_id, member_id,
                amount::text AS amount, status::text AS status, provider,
                provider_request_id
           FROM funeral_spaces.society_payment_attempt
          WHERE external_reference = $1
          FOR UPDATE`,
        [externalReference],
      );
      const attempt = attemptResult.rows[0];
      if (!attempt) {
        this.logger.error(
          `Received a verified Stitch confirmation for unknown reference ${externalReference}.`,
        );
        throw new NotFoundException('Stitch payment reference was not found.');
      }
      if (attempt.provider !== 'stitch') {
        throw new BadRequestException(
          'The payment reference does not belong to a Stitch request.',
        );
      }
      if (
        attempt.provider_request_id &&
        attempt.provider_request_id !== providerRequestId
      ) {
        throw new BadRequestException(
          'Stitch payment request ID does not match the stored request.',
        );
      }
      if (amountToCents(attempt.amount) !== amountCents) {
        throw new BadRequestException(
          'Stitch payment amount does not match the stored request.',
        );
      }

      const insertedEvent = await clientConnection.query(
        `INSERT INTO funeral_spaces.society_payment_webhook_event
            (provider_event_id, payment_attempt_id, event_type, confirmation_status)
         VALUES ($1, $2, 'payment.confirmation', $3)
         ON CONFLICT (provider_event_id) DO NOTHING
         RETURNING provider_event_id`,
        [providerEventId, attempt.payment_attempt_id, status],
      );
      if (!insertedEvent.rowCount) return { status: 'duplicate' };
      if (attempt.status === 'received' || attempt.status === 'received_unapplied') {
        return { status: 'already_received' };
      }

      if (status === 'PaymentUnsettled') {
        await clientConnection.query(
          `UPDATE funeral_spaces.society_payment_attempt
              SET provider_request_id = coalesce(provider_request_id, $2),
                  provider_status = $3,
                  status = CASE
                    WHEN status IN ('received', 'received_unapplied') THEN status
                    ELSE 'unsettled'::funeral_spaces.society_payment_status
                  END,
                  updated_at = now()
            WHERE payment_attempt_id = $1`,
          [attempt.payment_attempt_id, providerRequestId, status],
        );
        return { status: 'unsettled' };
      }

      return this.recordSuccessfulPayment(clientConnection, {
        attempt,
        providerRequestId,
        providerStatus: status,
        amountCents,
      });
    });
  }

  private async recordSuccessfulPayment(
    client: PoolClient,
    input: {
      attempt: {
        payment_attempt_id: string;
        contribution_id: string;
        amount: string;
        status: string;
      };
      providerRequestId: string;
      providerStatus: string;
      amountCents: number;
    },
  ): Promise<{ status: string }> {
    const contributionResult = await client.query<{
      amount_due: string;
      amount_paid: string;
    }>(
      `SELECT amount_due::text, amount_paid::text
         FROM funeral_spaces.society_contribution
        WHERE contribution_id = $1
        FOR UPDATE`,
      [input.attempt.contribution_id],
    );
    const contribution = contributionResult.rows[0];
    if (!contribution) {
      throw new NotFoundException('Contribution period was not found.');
    }
    const remainingCents =
      amountToCents(contribution.amount_due) -
      amountToCents(contribution.amount_paid);
    if (input.amountCents > remainingCents) {
      await client.query(
        `UPDATE funeral_spaces.society_payment_attempt
            SET provider_request_id = coalesce(provider_request_id, $2),
                provider_status = $3,
                status = 'received_unapplied',
                updated_at = now()
          WHERE payment_attempt_id = $1`,
        [
          input.attempt.payment_attempt_id,
          input.providerRequestId,
          input.providerStatus,
        ],
      );
      this.logger.error(
        `Received payment ${input.attempt.payment_attempt_id} exceeds its remaining contribution balance.`,
      );
      return { status: 'received_unapplied' };
    }

    await client.query(
      `UPDATE funeral_spaces.society_contribution
          SET amount_paid = amount_paid + $2,
              status = CASE
                WHEN amount_paid + $2 >= amount_due THEN 'paid'::funeral_spaces.society_contribution_status
                ELSE 'partial'::funeral_spaces.society_contribution_status
              END,
              paid_at = now()
        WHERE contribution_id = $1`,
      [
        input.attempt.contribution_id,
        centsToAmount(input.amountCents),
      ],
    );
    await client.query(
      `UPDATE funeral_spaces.society_payment_attempt
          SET provider_request_id = coalesce(provider_request_id, $2),
              provider_status = $3,
              status = 'received',
              updated_at = now()
        WHERE payment_attempt_id = $1`,
      [
        input.attempt.payment_attempt_id,
        input.providerRequestId,
        input.providerStatus,
      ],
    );
    return { status: 'received' };
  }

  private async getContribution(
    societyId: string,
    memberId: string,
    contributionId: string,
  ): Promise<PaymentContributionRow> {
    const result = await this.database.query<PaymentContributionRow>(
      `SELECT contribution_id,
              period_start::text AS period_start,
              due_date::text AS due_date,
              amount_due::text AS amount_due,
              amount_paid::text AS amount_paid,
              (amount_due - amount_paid)::text AS amount_remaining,
              status::text AS status
         FROM funeral_spaces.society_contribution
        WHERE contribution_id = $1
          AND society_id = $2
          AND member_id = $3`,
      [contributionId, societyId, memberId],
    );
    const contribution = result.rows[0];
    if (!contribution) {
      throw new NotFoundException('Contribution period was not found.');
    }
    if (contribution.status === 'waived') {
      throw new ConflictException('A waived contribution cannot be paid.');
    }
    return contribution;
  }

  private requireMember(access: SocietyAccessRow): string {
    if (!access.member_id) {
      throw new ForbiddenException(
        'An active Society member account is required to make a payment.',
      );
    }
    return access.member_id;
  }

  private requirePaymentManager(access: SocietyAccessRow): void {
    if (!this.canManagePayments(access)) {
      throw new ForbiddenException(
        'Only the Chairperson or Treasurer can manage Society payment details or review proofs.',
      );
    }
  }

  private canManagePayments(access: SocietyAccessRow): boolean {
    return access.office_roles.some((role) =>
      ['chairperson', 'treasurer'].includes(role),
    );
  }

  private isStitchConfigured(merchantId: string | null | undefined): boolean {
    if (
      !merchantId ||
      !process.env.STITCH_CLIENT_ID?.trim() ||
      !process.env.STITCH_CLIENT_SECRET?.trim() ||
      !process.env.STITCH_WEBHOOK_SECRET?.trim()
    ) {
      return false;
    }

    try {
      return new URL(process.env.STITCH_REDIRECT_URI ?? '').protocol === 'https:';
    } catch {
      return false;
    }
  }
}

function decodeImage(base64: string, mimeType: string): Buffer {
  const image = Buffer.from(base64, 'base64');
  if (image.length < 1 || image.length > 5 * 1024 * 1024) {
    throw new BadRequestException('The proof image must be 5 MB or smaller.');
  }

  const isJpeg =
    mimeType === 'image/jpeg' &&
    image[0] === 0xff &&
    image[1] === 0xd8 &&
    image[2] === 0xff;
  const isPng =
    mimeType === 'image/png' &&
    image.subarray(0, 8).equals(
      Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    );
  const isWebp =
    mimeType === 'image/webp' &&
    image.subarray(0, 4).toString('ascii') === 'RIFF' &&
    image.subarray(8, 12).toString('ascii') === 'WEBP';
  if (!isJpeg && !isPng && !isWebp) {
    throw new BadRequestException(
      'The proof image content does not match its image type.',
    );
  }
  return image;
}

function amountToCents(amount: string | number): number {
  const normalized = String(amount).trim();
  if (!/^\d+(?:\.\d{1,2})?$/.test(normalized)) {
    throw new BadRequestException('Payment amount is invalid.');
  }
  const [whole, fraction = ''] = normalized.split('.');
  return Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
}

function centsToAmount(cents: number): number {
  return cents / 100;
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error !== null &&
    typeof error === 'object' &&
    'code' in error &&
    (error as { code?: string }).code === '23505'
  );
}
