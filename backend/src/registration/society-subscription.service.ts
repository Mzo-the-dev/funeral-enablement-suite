import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { createHash, randomUUID } from 'node:crypto';
import type { PoolClient } from 'pg';

import { DatabaseService } from '../database/database.service';
import { RegistrationService } from './registration.service';
import { SocietyOnboardingService } from './society-onboarding.service';
import {
  PaystackPaymentService,
  SocietySubscriptionInterval,
} from './paystack-payment.service';
import { PushNotificationService } from './push-notification.service';

interface SubscriptionCheckout {
  societyId: string;
  billingInterval: SocietySubscriptionInterval;
  amountMinor: number;
  providerPlanCode: string;
  customerEmail: string;
  reference: string;
}

interface PlatformAdminSubscriptionAlert {
  societyId: string;
  societyName: string;
  installationIds: string[];
}

@Injectable()
export class SocietySubscriptionService {
  private readonly logger = new Logger(SocietySubscriptionService.name);

  constructor(
    private readonly database: DatabaseService,
    private readonly registrations: RegistrationService,
    private readonly societyOnboarding: SocietyOnboardingService,
    private readonly paystack: PaystackPaymentService,
    private readonly pushNotifications: PushNotificationService,
  ) {}

  async startCheckout(
    sessionToken: string | undefined,
    societyId: string,
    billingInterval: SocietySubscriptionInterval,
  ): Promise<Record<string, unknown>> {
    const plan = this.paystack.getPlan(billingInterval);
    const checkout = await this.database.transaction(async (client) => {
      await this.registrations.requirePlatformAdmin(sessionToken, client);
      const societyResult = await client.query<{
        status: string;
        contact_email: string | null;
      }>(
        `SELECT society.status::text AS status,
                registered.contact_email
           FROM funeral_spaces.society society
           LEFT JOIN funeral_spaces.society_registered_details registered
             ON registered.society_id = society.society_id
          WHERE society.society_id = $1
          FOR UPDATE OF society`,
        [societyId],
      );
      const society = societyResult.rows[0];
      if (!society) throw new NotFoundException('Society was not found.');
      if (society.status !== 'onboarding') {
        throw new ConflictException(
          'A subscription payment link can only be created during onboarding.',
        );
      }
      if (!society.contact_email?.trim()) {
        throw new ConflictException(
          'Add the Society representative’s contact email before creating a payment link.',
        );
      }

      const subscriptionResult = await client.query<{
        billing_interval: SocietySubscriptionInterval;
        amount_minor: number;
        provider_plan_code: string;
        status: string;
        initial_payment_received_at: Date | null;
      }>(
        `SELECT billing_interval::text,
                amount_minor,
                provider_plan_code,
                status::text,
                initial_payment_received_at
           FROM funeral_spaces.society_platform_subscription
          WHERE society_id = $1
          FOR UPDATE`,
        [societyId],
      );
      const subscription = subscriptionResult.rows[0];
      if (!subscription) {
        await client.query(
          `INSERT INTO funeral_spaces.society_platform_subscription
              (society_id, billing_interval, amount_minor, provider_plan_code)
           VALUES ($1, $2, $3, $4)`,
          [societyId, billingInterval, plan.amountMinor, plan.planCode],
        );
      } else {
        if (
          subscription.status === 'cancelled' ||
          subscription.initial_payment_received_at
        ) {
          throw new ConflictException(
            'This Society already has a subscription payment or subscription record. Refresh its status before continuing.',
          );
        }
        if (
          subscription.billing_interval !== billingInterval &&
          subscription.status !== 'pending_payment'
        ) {
          throw new ConflictException(
            'The selected subscription plan cannot be changed in its current state.',
          );
        }
      }

      const existingCheckoutResult = await client.query<{
        provider_reference: string;
        amount_minor: number;
        authorization_url: string | null;
        status: string;
      }>(
        `SELECT provider_reference, amount_minor, authorization_url,
                status::text
           FROM funeral_spaces.society_platform_subscription_checkout
          WHERE society_id = $1
            AND status IN ('initializing', 'pending')
          ORDER BY created_at DESC
          LIMIT 1
          FOR UPDATE`,
        [societyId],
      );
      const existingCheckout = existingCheckoutResult.rows[0];
      if (existingCheckout) {
        if (
          existingCheckout.status !== 'pending' ||
          !existingCheckout.authorization_url
        ) {
          throw new ConflictException(
            'The subscription payment link is being prepared. Try again shortly.',
          );
        }
        if (existingCheckout.amount_minor !== plan.amountMinor) {
          throw new ConflictException(
            'A payment link for the previous subscription price is still open. Refresh its payment status before continuing.',
          );
        }
        return {
          existing: true as const,
          societyId,
          billingInterval,
          amountMinor: existingCheckout.amount_minor,
          reference: existingCheckout.provider_reference,
          authorizationUrl: existingCheckout.authorization_url,
          customerEmail: society.contact_email.trim().toLowerCase(),
          providerPlanCode: plan.planCode,
        };
      }

      if (subscription && subscription.billing_interval !== billingInterval) {
        await client.query(
          `UPDATE funeral_spaces.society_platform_subscription
              SET billing_interval = $2,
                  amount_minor = $3,
                  provider_plan_code = $4,
                  updated_at = now()
            WHERE society_id = $1`,
          [societyId, billingInterval, plan.amountMinor, plan.planCode],
        );
      }

      const reference = `FS-${randomUUID().replace(/-/g, '').toUpperCase()}`;
      await client.query(
        `INSERT INTO funeral_spaces.society_platform_subscription_checkout
            (society_id, provider_reference, amount_minor, status)
         VALUES ($1, $2, $3, 'initializing')`,
        [societyId, reference, plan.amountMinor],
      );
      return {
        existing: false as const,
        societyId,
        billingInterval,
        amountMinor: plan.amountMinor,
        reference,
        customerEmail: society.contact_email.trim().toLowerCase(),
        providerPlanCode: plan.planCode,
      };
    });

    if ('authorizationUrl' in checkout) {
      return {
        society_id: checkout.societyId,
        billing_interval: checkout.billingInterval,
        amount_minor: checkout.amountMinor,
        currency_code: 'ZAR',
        reference: checkout.reference,
        authorization_url: checkout.authorizationUrl,
        status: 'pending',
        reused_payment_link: true,
      };
    }

    let result: { authorizationUrl: string };
    try {
      result = await this.paystack.initializeSubscriptionCheckout({
        amountMinor: checkout.amountMinor,
        billingInterval: checkout.billingInterval,
        customerEmail: checkout.customerEmail,
        providerPlanCode: checkout.providerPlanCode,
        reference: checkout.reference,
        societyId: checkout.societyId,
      });
    } catch (error) {
      await this.database.query(
        `UPDATE funeral_spaces.society_platform_subscription_checkout
            SET status = 'failed', updated_at = now()
          WHERE provider_reference = $1 AND status = 'initializing'`,
        [checkout.reference],
      );
      throw error;
    }

    await this.database.query(
      `UPDATE funeral_spaces.society_platform_subscription_checkout
          SET status = 'pending',
              authorization_url = $2,
              updated_at = now()
        WHERE provider_reference = $1 AND status = 'initializing'`,
      [checkout.reference, result.authorizationUrl],
    );
    return {
      society_id: checkout.societyId,
      billing_interval: checkout.billingInterval,
      amount_minor: checkout.amountMinor,
      currency_code: 'ZAR',
      reference: checkout.reference,
      authorization_url: result.authorizationUrl,
      status: 'pending',
      reused_payment_link: false,
    };
  }

  async verifyPendingCheckout(
    sessionToken: string | undefined,
    societyId: string,
  ): Promise<Record<string, unknown>> {
    await this.registrations.requirePlatformAdmin(sessionToken);
    const checkout = await this.database.query<{
      provider_reference: string;
    }>(
      `SELECT checkout.provider_reference
         FROM funeral_spaces.society_platform_subscription_checkout checkout
        WHERE checkout.society_id = $1
          AND checkout.status IN ('pending', 'succeeded')
        ORDER BY checkout.created_at DESC
        LIMIT 1`,
      [societyId],
    );
    if (!checkout.rowCount) {
      throw new ConflictException(
        'There is no pending Society subscription checkout to verify.',
      );
    }
    return this.verifyCheckoutReference(
      checkout.rows[0].provider_reference,
    );
  }

  async verifyCheckoutCallback(
    reference: string | undefined,
  ): Promise<Record<string, unknown>> {
    const normalizedReference = reference?.trim();
    if (!normalizedReference || normalizedReference.length > 100) {
      throw new BadRequestException(
        'The Paystack callback did not include a valid transaction reference.',
      );
    }
    return this.verifyCheckoutReference(normalizedReference);
  }

  private async verifyCheckoutReference(
    reference: string,
  ): Promise<Record<string, unknown>> {
    const checkout = await this.database.query<{
      society_id: string;
      amount_minor: number;
      billing_interval: SocietySubscriptionInterval;
      provider_plan_code: string;
      subscription_status: string;
      has_initial_payment: boolean;
    }>(
      `SELECT checkout.society_id,
              checkout.amount_minor,
              subscription.billing_interval::text,
              subscription.provider_plan_code,
              subscription.status::text AS subscription_status,
              subscription.initial_payment_received_at IS NOT NULL
                AS has_initial_payment
         FROM funeral_spaces.society_platform_subscription_checkout checkout
         JOIN funeral_spaces.society_platform_subscription subscription
           ON subscription.society_id = checkout.society_id
        WHERE checkout.provider_reference = $1
          AND checkout.status IN ('pending', 'succeeded')`,
      [reference],
    );
    if (!checkout.rowCount) {
      throw new NotFoundException(
        'No pending Society subscription checkout matches this reference.',
      );
    }

    const transaction = await this.paystack.verifyTransaction(reference);
    if (transaction.reference !== reference) {
      throw new ConflictException(
        'The verified transaction reference did not match the Society checkout.',
      );
    }
    if (transaction.status !== 'success') {
      return { status: 'pending' };
    }
    if (transaction.currency !== 'ZAR') {
      throw new ConflictException(
        'The verified Paystack transaction currency does not match the Society subscription.',
      );
    }

    const fields = readProviderFields(transaction);
    const verified = await this.database.transaction(async (client) => {
      const currentCheckout = await client.query<{
        society_id: string;
        amount_minor: number;
        billing_interval: SocietySubscriptionInterval;
        provider_plan_code: string;
        subscription_status: string;
        has_initial_payment: boolean;
      }>(
        `SELECT checkout.society_id,
                checkout.amount_minor,
                subscription.billing_interval::text,
                subscription.provider_plan_code,
                subscription.status::text AS subscription_status,
                subscription.initial_payment_received_at IS NOT NULL
                  AS has_initial_payment
           FROM funeral_spaces.society_platform_subscription_checkout checkout
           JOIN funeral_spaces.society_platform_subscription subscription
             ON subscription.society_id = checkout.society_id
          WHERE checkout.provider_reference = $1
            AND checkout.status IN ('pending', 'succeeded')
          FOR UPDATE OF checkout, subscription`,
        [reference],
      );
      if (!currentCheckout.rowCount) {
        throw new ConflictException(
          'The Society subscription checkout is no longer available for verification.',
        );
      }
      const societyId = currentCheckout.rows[0].society_id;
      await this.processSuccessfulCharge(client, transaction, fields);
      await this.societyOnboarding.tryAutoActivateSociety(client, societyId);

      const state = await client.query<{
        checkout_status: string;
        payment_received: boolean;
        society_status: string;
      }>(
        `SELECT checkout.status::text AS checkout_status,
                (subscription.initial_payment_received_at IS NOT NULL)
                  AS payment_received,
                society.status::text AS society_status
           FROM funeral_spaces.society_platform_subscription_checkout checkout
           JOIN funeral_spaces.society_platform_subscription subscription
             ON subscription.society_id = checkout.society_id
           JOIN funeral_spaces.society society
             ON society.society_id = checkout.society_id
          WHERE checkout.provider_reference = $1`,
        [reference],
      );
      const finalState = state.rows[0];
      if (
        !finalState ||
        finalState.checkout_status !== 'succeeded' ||
        !finalState.payment_received
      ) {
        throw new ConflictException(
          'Paystack confirmed the transaction, but it could not be linked to this Society checkout.',
        );
      }
      return finalState.society_status;
    });

    return {
      status: 'success',
      society_status: verified,
    };
  }

  async handleWebhook(
    rawBody: Buffer,
    signature: string,
  ): Promise<{ status: string }> {
    this.paystack.verifyWebhook(rawBody, signature);
    let body: unknown;
    try {
      body = JSON.parse(rawBody.toString('utf8'));
    } catch {
      throw new BadRequestException('Paystack webhook body is invalid JSON.');
    }
    if (!isRecord(body) || typeof body.event !== 'string' || !isRecord(body.data)) {
      throw new BadRequestException('Paystack webhook payload is invalid.');
    }

    const eventType = body.event;
    const data = body.data;
    const fields = readProviderFields(data);
    const eventHash = createHash('sha256').update(rawBody).digest('hex');
    let adminAlert: PlatformAdminSubscriptionAlert | null = null;
    const result = await this.database.transaction(async (client) => {
      const inserted = await client.query(
        `INSERT INTO funeral_spaces.society_platform_subscription_webhook_event
            (event_hash, event_type, provider_reference,
             provider_transaction_id, provider_subscription_code,
             provider_customer_code, provider_plan_code, customer_email,
             provider_next_payment_date)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
         ON CONFLICT (event_hash) DO NOTHING
         RETURNING event_hash`,
        [
          eventHash,
          eventType,
          fields.reference,
          fields.transactionId,
          fields.subscriptionCode,
          fields.customerCode,
          fields.planCode,
          fields.customerEmail,
          fields.nextPaymentDate,
        ],
      );
      if (!inserted.rowCount) return { status: 'duplicate' };

      switch (eventType) {
        case 'subscription.create': {
          const societyId = await this.linkCreatedSubscription(client, fields);
          if (societyId) {
            await this.societyOnboarding.tryAutoActivateSociety(
              client,
              societyId,
            );
          }
          return { status: 'processed' };
        }
        case 'invoice.create':
          await this.updateNextPaymentDate(client, fields);
          return { status: 'processed' };
        case 'charge.success': {
          const societyId = await this.processSuccessfulCharge(
            client,
            data,
            fields,
          );
          if (societyId) {
            await this.societyOnboarding.tryAutoActivateSociety(
              client,
              societyId,
            );
          }
          return { status: 'processed' };
        }
        case 'charge.failed':
          await this.processFailedCharge(client, fields.reference);
          return { status: 'processed' };
        case 'invoice.payment_failed':
          const societyId = await this.markSubscriptionPastDue(client, fields);
          adminAlert = societyId
            ? await this.getPlatformAdminSubscriptionAlert(client, societyId)
            : null;
          return { status: 'processed' };
        case 'subscription.not_renew':
          await this.markSubscriptionNotRenewing(client, fields);
          return { status: 'processed' };
        case 'subscription.disable':
          await this.markSubscriptionCancelled(client, fields);
          return { status: 'processed' };
        default:
          this.logger.warn(`Ignoring unsupported Paystack event: ${eventType}`);
          return { status: 'ignored' };
      }
    });
    if (adminAlert) {
      await this.notifyPlatformAdminsOfPastDueSubscription(adminAlert);
    }
    return result;
  }

  private async getPlatformAdminSubscriptionAlert(
    client: PoolClient,
    societyId: string,
  ): Promise<PlatformAdminSubscriptionAlert | null> {
    const result = await client.query<{
      installation_id: string;
      society_name: string;
    }>(
      `SELECT DISTINCT device.firebase_installation_id AS installation_id,
              society.display_name AS society_name
         FROM funeral_spaces.society society
         LEFT JOIN funeral_spaces.platform_admin admin
           ON admin.is_active = true
         LEFT JOIN funeral_spaces.app_user account
           ON account.user_id = admin.user_id
          AND account.status = 'active'
         LEFT JOIN funeral_spaces.push_device device
           ON device.user_id = account.user_id
        WHERE society.society_id = $1
          AND society.status = 'active'`,
      [societyId],
    );
    const societyName = result.rows[0]?.society_name;
    if (!societyName) {
      this.logger.warn(
        `Could not find active Society ${societyId} for its past-due subscription notification.`,
      );
      return null;
    }
    return {
      societyId,
      societyName,
      installationIds: result.rows.flatMap((row) =>
        row.installation_id ? [row.installation_id] : [],
      ),
    };
  }

  private async notifyPlatformAdminsOfPastDueSubscription(
    alert: PlatformAdminSubscriptionAlert,
  ): Promise<void> {
    const status = await this.pushNotifications.notifyPlatformAdmins(
      alert.installationIds,
      alert.societyId,
      alert.societyName,
    );
    if (status !== 'sent') {
      this.logger.warn(
        `Past-due subscription alert for Society ${alert.societyId} was not pushed to platform admins (${status}); it remains available in the admin queue.`,
      );
    }
  }

  private async linkCreatedSubscription(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<string | null> {
    if (!fields.subscriptionCode) {
      this.logger.warn(
        'Paystack subscription.create event did not include a subscription code.',
      );
      return null;
    }
    const candidates = await client.query<{ society_id: string }>(
      `SELECT subscription.society_id
         FROM funeral_spaces.society_platform_subscription subscription
         JOIN funeral_spaces.society_registered_details details
           ON details.society_id = subscription.society_id
        WHERE subscription.provider_subscription_code IS NULL
          AND subscription.status <> 'cancelled'
          AND (
            ($1::text IS NOT NULL
              AND subscription.provider_customer_code = $1)
            OR ($2::text IS NOT NULL
              AND lower(details.contact_email) = $2)
          )
          AND ($3::text IS NULL
            OR subscription.provider_plan_code = $3)
        FOR UPDATE OF subscription`,
      [fields.customerCode, fields.customerEmail, fields.planCode],
    );
    if (candidates.rowCount !== 1) {
      this.logger.warn(
        'Could not uniquely match a Paystack subscription.create event; the subscription remains pending until a matching charge event arrives.',
      );
      return null;
    }
    const societyId = candidates.rows[0].society_id;
    await this.saveProviderSubscription(client, societyId, fields);
    return societyId;
  }

  private async processSuccessfulCharge(
    client: PoolClient,
    data: Record<string, unknown>,
    fields: ProviderFields,
  ): Promise<string | null> {
    if (
      typeof data.amount !== 'number' ||
      !Number.isSafeInteger(data.amount) ||
      data.currency !== 'ZAR' ||
      (typeof data.status === 'string' && data.status !== 'success') ||
      !fields.transactionId
    ) {
      throw new BadRequestException(
        'Paystack charge details are incomplete or do not match the supported currency.',
      );
    }

    const checkoutResult = fields.reference
      ? await client.query<{
          society_id: string;
          amount_minor: number;
          status: string;
        billing_interval: SocietySubscriptionInterval;
        subscription_status: string;
        has_initial_payment: boolean;
          provider_plan_code: string;
        }>(
        `SELECT checkout.society_id,
                checkout.amount_minor,
                checkout.status::text,
                subscription.billing_interval::text,
                subscription.status::text AS subscription_status,
                subscription.initial_payment_received_at IS NOT NULL
                  AS has_initial_payment,
                  subscription.provider_plan_code
             FROM funeral_spaces.society_platform_subscription_checkout checkout
             JOIN funeral_spaces.society_platform_subscription subscription
               ON subscription.society_id = checkout.society_id
            WHERE checkout.provider_reference = $1
            FOR UPDATE OF checkout, subscription`,
          [fields.reference],
        )
      : { rows: [], rowCount: 0 };

    if (checkoutResult.rowCount) {
      const checkout = checkoutResult.rows[0];
      if (checkout.status === 'failed') {
        throw new ConflictException(
          'This Paystack checkout has been retired and cannot be recorded as a payment.',
        );
      }
      if (checkout.amount_minor !== data.amount) {
        const plan = this.paystack.getPlan(checkout.billing_interval);
        if (
          checkout.status !== 'pending' ||
          checkout.subscription_status !== 'pending_payment' ||
          checkout.has_initial_payment ||
          data.amount !== plan.amountMinor ||
          checkout.provider_plan_code !== plan.planCode ||
          (fields.planCode !== null && fields.planCode !== plan.planCode)
        ) {
          throw new BadRequestException(
            'Paystack charge amount does not match the Society subscription price.',
          );
        }
        await client.query(
          `UPDATE funeral_spaces.society_platform_subscription
              SET amount_minor = $2, updated_at = now()
            WHERE society_id = $1
              AND status = 'pending_payment'
              AND initial_payment_received_at IS NULL`,
          [checkout.society_id, data.amount],
        );
        await client.query(
          `UPDATE funeral_spaces.society_platform_subscription_checkout
              SET amount_minor = $2, updated_at = now()
            WHERE provider_reference = $1
              AND status = 'pending'`,
          [fields.reference, data.amount],
        );
      }
      const payment = await this.insertSuccessfulPayment(
        client,
        checkout.society_id,
        fields,
        data.amount,
      );
      if (!payment) return null;

      await client.query(
        `UPDATE funeral_spaces.society_platform_subscription_checkout
            SET status = 'succeeded',
                provider_transaction_id = $2,
                paid_at = coalesce($3::timestamptz, now()),
                updated_at = now()
          WHERE provider_reference = $1`,
        [fields.reference, fields.transactionId, fields.paidAt],
      );
      await client.query(
        `UPDATE funeral_spaces.society_platform_subscription
            SET initial_payment_received_at =
                  coalesce(initial_payment_received_at, $2::timestamptz, now()),
                last_paid_at = coalesce($2::timestamptz, now()),
                provider_customer_code =
                  coalesce($3, provider_customer_code),
                next_payment_date =
                  coalesce($4::date, next_payment_date),
                status = CASE
                  WHEN provider_subscription_created_at IS NOT NULL
                    THEN 'active'::funeral_spaces.society_platform_subscription_status
                  ELSE 'pending_payment'::funeral_spaces.society_platform_subscription_status
                END,
                updated_at = now()
          WHERE society_id = $1`,
        [
          checkout.society_id,
          fields.paidAt,
          fields.customerCode,
          fields.nextPaymentDate,
        ],
      );
      if (!fields.subscriptionCode && fields.customerCode) {
        const createdSubscription = await client.query<{
          provider_subscription_code: string;
          next_payment_date: string | null;
        }>(
          `SELECT provider_subscription_code,
                  provider_next_payment_date::text AS next_payment_date
             FROM funeral_spaces.society_platform_subscription_webhook_event
            WHERE event_type = 'subscription.create'
              AND provider_customer_code = $1
              AND ($2::text IS NULL OR provider_plan_code = $2)
              AND provider_subscription_code IS NOT NULL
            ORDER BY received_at DESC
            LIMIT 2`,
          [fields.customerCode, checkout.provider_plan_code],
        );
        if (createdSubscription.rowCount === 1) {
          await this.saveProviderSubscription(
            client,
            checkout.society_id,
            {
              ...fields,
              subscriptionCode:
                createdSubscription.rows[0].provider_subscription_code,
              nextPaymentDate:
                createdSubscription.rows[0].next_payment_date ??
                fields.nextPaymentDate,
            },
          );
        }
      }
      return checkout.society_id;
    }

    const subscription = await this.findSubscription(client, fields);
    if (!subscription) {
      this.logger.warn(
        `Received a verified Paystack charge with no matching subscription record (reference ${fields.reference ?? 'missing'}).`,
      );
      return null;
    }
    if (subscription.amount_minor !== data.amount) {
      throw new BadRequestException(
        'Paystack renewal amount does not match the Society subscription price.',
      );
    }
    const payment = await this.insertSuccessfulPayment(
      client,
      subscription.society_id,
      fields,
      data.amount,
    );
    if (!payment) return null;

    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET status = 'active',
              last_paid_at = coalesce($2::timestamptz, now()),
              next_payment_date = coalesce($3::date, next_payment_date),
              updated_at = now()
        WHERE society_id = $1`,
      [subscription.society_id, fields.paidAt, fields.nextPaymentDate],
    );
    return subscription.society_id;
  }

  private async insertSuccessfulPayment(
    client: PoolClient,
    societyId: string,
    fields: ProviderFields,
    amountMinor: number,
  ): Promise<boolean> {
    const result = await client.query(
      `INSERT INTO funeral_spaces.society_platform_subscription_payment
          (society_id, provider_transaction_id, provider_reference,
           amount_minor, currency_code, paid_at)
       VALUES ($1, $2, $3, $4, 'ZAR', coalesce($5::timestamptz, now()))
       ON CONFLICT (provider_transaction_id) DO NOTHING
       RETURNING payment_id`,
      [
        societyId,
        fields.transactionId,
        fields.reference ?? `transaction-${fields.transactionId}`,
        amountMinor,
        fields.paidAt,
      ],
    );
    return (result.rowCount ?? 0) > 0;
  }

  private async processFailedCharge(
    client: PoolClient,
    reference: string | null,
  ): Promise<void> {
    if (!reference) {
      this.logger.warn('Paystack charge.failed event did not include a reference.');
      return;
    }
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription_checkout
          SET status = 'failed', updated_at = now()
        WHERE provider_reference = $1
          AND status IN ('initializing', 'pending')`,
      [reference],
    );
  }

  private async markSubscriptionPastDue(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<string | null> {
    const subscription = await this.findSubscription(client, fields);
    if (!subscription) {
      this.logger.warn(
        'Could not match Paystack invoice.payment_failed to a Society subscription.',
      );
      return null;
    }
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET status = 'past_due', updated_at = now()
        WHERE society_id = $1`,
      [subscription.society_id],
    );
    return subscription.society_id;
  }

  private async markSubscriptionNotRenewing(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<void> {
    const subscription = await this.findSubscription(client, fields);
    if (!subscription) {
      this.logger.warn(
        'Could not match Paystack subscription.not_renew to a Society subscription.',
      );
      return;
    }
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET will_not_renew = true, updated_at = now()
        WHERE society_id = $1`,
      [subscription.society_id],
    );
  }

  private async markSubscriptionCancelled(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<void> {
    const subscription = await this.findSubscription(client, fields);
    if (!subscription) {
      this.logger.warn(
        'Could not match Paystack subscription.disable to a Society subscription.',
      );
      return;
    }
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET status = 'cancelled',
              will_not_renew = true,
              updated_at = now()
        WHERE society_id = $1`,
      [subscription.society_id],
    );
  }

  private async updateNextPaymentDate(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<void> {
    const subscription = await this.findSubscription(client, fields);
    if (!subscription || !fields.nextPaymentDate) return;
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET next_payment_date = $2::date, updated_at = now()
        WHERE society_id = $1`,
      [subscription.society_id, fields.nextPaymentDate],
    );
  }

  private async findSubscription(
    client: PoolClient,
    fields: ProviderFields,
  ): Promise<{ society_id: string; amount_minor: number } | null> {
    const result = await client.query<{
      society_id: string;
      amount_minor: number;
    }>(
      `SELECT society_id, amount_minor
         FROM funeral_spaces.society_platform_subscription
        WHERE (
          ($1::text IS NOT NULL AND provider_subscription_code = $1)
          OR (
            $2::text IS NOT NULL
            AND provider_customer_code = $2
            AND ($3::text IS NULL OR provider_plan_code = $3)
          )
        )
        ORDER BY society_id
        LIMIT 2
        FOR UPDATE`,
      [fields.subscriptionCode, fields.customerCode, fields.planCode],
    );
    if (result.rowCount !== 1) return null;
    return result.rows[0];
  }

  private async saveProviderSubscription(
    client: PoolClient,
    societyId: string,
    fields: ProviderFields,
  ): Promise<void> {
    await client.query(
      `UPDATE funeral_spaces.society_platform_subscription
          SET provider_subscription_code =
                coalesce($2, provider_subscription_code),
              provider_customer_code =
                coalesce($3, provider_customer_code),
              provider_subscription_created_at =
                coalesce(provider_subscription_created_at, now()),
              next_payment_date = coalesce($4::date, next_payment_date),
              status = CASE
                WHEN initial_payment_received_at IS NOT NULL
                  THEN 'active'::funeral_spaces.society_platform_subscription_status
                ELSE 'pending_payment'::funeral_spaces.society_platform_subscription_status
              END,
              updated_at = now()
        WHERE society_id = $1`,
      [
        societyId,
        fields.subscriptionCode,
        fields.customerCode,
        fields.nextPaymentDate,
      ],
    );
  }
}

interface ProviderFields {
  reference: string | null;
  transactionId: string | null;
  subscriptionCode: string | null;
  customerCode: string | null;
  planCode: string | null;
  customerEmail: string | null;
  nextPaymentDate: string | null;
  paidAt: string | null;
}

function readProviderFields(data: Record<string, unknown>): ProviderFields {
  const subscription = asRecord(data.subscription) ?? data;
  const customer = asRecord(data.customer) ?? asRecord(subscription.customer);
  const plan = asRecord(data.plan) ?? asRecord(subscription.plan);

  return {
    reference: stringOrNull(data.reference),
    transactionId: scalarStringOrNull(data.id),
    subscriptionCode:
      stringOrNull(subscription.subscription_code) ??
      stringOrNull(data.subscription_code),
    customerCode:
      stringOrNull(customer?.customer_code) ??
      stringOrNull(data.customer_code),
    planCode:
      stringOrNull(plan?.plan_code) ?? stringOrNull(data.plan_code),
    customerEmail:
      stringOrNull(customer?.email)?.trim().toLowerCase() ??
      stringOrNull(data.email)?.trim().toLowerCase() ??
      null,
    nextPaymentDate: dateOrNull(
      subscription.next_payment_date ?? data.next_payment_date,
    ),
    paidAt: timestampOrNull(data.paid_at),
  };
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return isRecord(value) ? value : null;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function stringOrNull(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function scalarStringOrNull(value: unknown): string | null {
  if (typeof value === 'string' && value.trim()) return value.trim();
  if (typeof value === 'number' && Number.isSafeInteger(value)) {
    return String(value);
  }
  return null;
}

function dateOrNull(value: unknown): string | null {
  const timestamp = timestampOrNull(value);
  return timestamp ? timestamp.slice(0, 10) : null;
}

function timestampOrNull(value: unknown): string | null {
  if (typeof value !== 'string' || !Number.isFinite(Date.parse(value))) {
    return null;
  }
  return value;
}
