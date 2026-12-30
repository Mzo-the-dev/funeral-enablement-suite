import {
  BadRequestException,
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { createHmac, timingSafeEqual } from 'node:crypto';

export type SocietySubscriptionInterval = 'monthly' | 'annually';

export interface PaystackPlan {
  amountMinor: number;
  planCode: string;
}

@Injectable()
export class PaystackPaymentService {
  private readonly logger = new Logger(PaystackPaymentService.name);

  getPlan(interval: SocietySubscriptionInterval): PaystackPlan {
    const planCode = (
      interval === 'monthly'
        ? process.env.PAYSTACK_MONTHLY_PLAN_CODE
        : process.env.PAYSTACK_ANNUAL_PLAN_CODE
    )?.trim();
    if (!planCode) {
      throw new ServiceUnavailableException(
        `The Paystack ${interval} plan is not configured.`,
      );
    }

    return {
      amountMinor: interval === 'monthly' ? 39900 : 478800,
      planCode,
    };
  }

  async initializeSubscriptionCheckout(input: {
    amountMinor: number;
    billingInterval: SocietySubscriptionInterval;
    customerEmail: string;
    providerPlanCode: string;
    reference: string;
    societyId: string;
  }): Promise<{ authorizationUrl: string }> {
    const secretKey = process.env.PAYSTACK_SECRET_KEY?.trim();
    if (!secretKey) {
      throw new ServiceUnavailableException(
        'Paystack payment credentials are not configured.',
      );
    }

    const callbackUrl = process.env.PAYSTACK_CALLBACK_URL?.trim();
    if (!callbackUrl) {
      throw new ServiceUnavailableException(
        'The Paystack callback URL is not configured.',
      );
    }
    let parsedCallbackUrl: URL;
    try {
      parsedCallbackUrl = new URL(callbackUrl);
    } catch {
      throw new ServiceUnavailableException(
        'The Paystack callback URL is not configured correctly.',
      );
    }
    if (parsedCallbackUrl.protocol !== 'https:') {
      throw new ServiceUnavailableException(
        'The Paystack callback URL must use HTTPS.',
      );
    }

    const payload: Record<string, unknown> = {
      email: input.customerEmail,
      amount: input.amountMinor,
      currency: 'ZAR',
      plan: input.providerPlanCode,
      reference: input.reference,
      metadata: {
        society_id: input.societyId,
        subscription_interval: input.billingInterval,
      },
    };
    payload.callback_url = callbackUrl;

    let response: Response;
    try {
      response = await fetch('https://api.paystack.co/transaction/initialize', {
        method: 'POST',
        headers: {
          authorization: `Bearer ${secretKey}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(10_000),
      });
    } catch (error) {
      this.logger.error(
        `Paystack checkout initialization failed: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      throw new ServiceUnavailableException(
        'Paystack is temporarily unavailable. Please try again later.',
      );
    }

    const body: unknown = await response.json().catch(() => null);
    if (
      !response.ok ||
      !isRecord(body) ||
      body.status !== true ||
      !isRecord(body.data) ||
      typeof body.data.authorization_url !== 'string' ||
      typeof body.data.reference !== 'string' ||
      body.data.reference !== input.reference
    ) {
      this.logger.error(
        `Paystack checkout initialization was unsuccessful (HTTP ${response.status}).`,
      );
      throw new ServiceUnavailableException(
        'Paystack could not create the subscription payment link.',
      );
    }

    let authorizationUrl: URL;
    try {
      authorizationUrl = new URL(body.data.authorization_url);
    } catch {
      this.logger.error('Paystack returned an invalid authorization URL.');
      throw new ServiceUnavailableException(
        'Paystack returned an invalid payment link.',
      );
    }
    if (authorizationUrl.protocol !== 'https:') {
      this.logger.error('Paystack returned a non-HTTPS authorization URL.');
      throw new ServiceUnavailableException(
        'Paystack returned an invalid payment link.',
      );
    }

    return { authorizationUrl: authorizationUrl.toString() };
  }

  async verifyTransaction(
    reference: string,
  ): Promise<Record<string, unknown>> {
    const secretKey = process.env.PAYSTACK_SECRET_KEY?.trim();
    if (!secretKey) {
      throw new ServiceUnavailableException(
        'Paystack payment credentials are not configured.',
      );
    }

    let response: Response;
    try {
      response = await fetch(
        `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
        {
          method: 'GET',
          headers: { authorization: `Bearer ${secretKey}` },
          signal: AbortSignal.timeout(10_000),
        },
      );
    } catch (error) {
      this.logger.error(
        `Paystack transaction verification failed: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      throw new ServiceUnavailableException(
        'Paystack is temporarily unavailable. Please try verifying the payment again.',
      );
    }

    const body: unknown = await response.json().catch(() => null);
    if (
      !response.ok ||
      !isRecord(body) ||
      body.status !== true ||
      !isRecord(body.data) ||
      typeof body.data.reference !== 'string' ||
      typeof body.data.status !== 'string' ||
      !Number.isSafeInteger(body.data.amount) ||
      typeof body.data.currency !== 'string' ||
      !(
        (typeof body.data.id === 'number' &&
          Number.isSafeInteger(body.data.id)) ||
        (typeof body.data.id === 'string' && body.data.id.trim())
      )
    ) {
      this.logger.error(
        `Paystack transaction verification was unsuccessful (HTTP ${response.status}).`,
      );
      throw new ServiceUnavailableException(
        'Paystack could not verify the transaction.',
      );
    }

    return body.data;
  }

  verifyWebhook(rawBody: Buffer, signature: string): void {
    const secretKey = process.env.PAYSTACK_SECRET_KEY?.trim();
    if (!secretKey) {
      throw new ServiceUnavailableException(
        'Paystack webhook verification is not configured.',
      );
    }
    if (!/^[\da-f]{128}$/i.test(signature)) {
      throw new BadRequestException('Paystack webhook signature is invalid.');
    }

    const expected = createHmac('sha512', secretKey).update(rawBody).digest();
    const received = Buffer.from(signature, 'hex');
    if (
      received.length !== expected.length ||
      !timingSafeEqual(expected, received)
    ) {
      throw new BadRequestException(
        'Paystack webhook signature verification failed.',
      );
    }
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}
