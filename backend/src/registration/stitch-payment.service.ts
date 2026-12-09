import {
  BadRequestException,
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { Webhook } from 'svix';

export interface StitchPaymentRequest {
  amount: number;
  beneficiaryReference: string;
  externalReference: string;
  merchantId: string;
  payerReference: string;
}

export interface StitchPaymentRequestResult {
  paymentRequestId: string;
  paymentUrl: string;
}

@Injectable()
export class StitchPaymentService {
  private readonly logger = new Logger(StitchPaymentService.name);
  private accessToken: string | null = null;
  private accessTokenExpiresAt = 0;

  async createPaymentRequest(
    input: StitchPaymentRequest,
  ): Promise<StitchPaymentRequestResult> {
    const redirectUri = process.env.STITCH_REDIRECT_URI?.trim();
    if (!redirectUri) {
      throw new ServiceUnavailableException(
        'Stitch return URL is not configured.',
      );
    }

    let url: URL;
    try {
      url = new URL(redirectUri);
    } catch {
      throw new ServiceUnavailableException(
        'Stitch return URL is not configured correctly.',
      );
    }
    if (url.protocol !== 'https:') {
      throw new ServiceUnavailableException(
        'Stitch return URL must use HTTPS.',
      );
    }

    const query = `
      mutation CreatePaymentRequest(
        $amount: MoneyInput!
        $payerReference: String!
        $beneficiaryReference: String!
        $externalReference: String!
        $merchantId: String!
        $expireAt: Date!
      ) {
        clientPaymentInitiationRequestCreate(input: {
          amount: $amount
          payerReference: $payerReference
          beneficiaryReference: $beneficiaryReference
          externalReference: $externalReference
          merchantId: $merchantId
          expireAt: $expireAt
          paymentMethods: { eft: { enabled: true }, card: { enabled: false } }
        }) {
          paymentInitiationRequest {
            id
            url
          }
        }
      }
    `;
    const response = await this.graphql<{
      clientPaymentInitiationRequestCreate?: {
        paymentInitiationRequest?: { id?: string; url?: string };
      };
    }>(query, {
      amount: { currency: 'ZAR', quantity: input.amount },
      payerReference: input.payerReference,
      beneficiaryReference: input.beneficiaryReference,
      externalReference: input.externalReference,
      merchantId: input.merchantId,
      expireAt: new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString(),
    });

    const paymentRequest =
      response.clientPaymentInitiationRequestCreate?.paymentInitiationRequest;
    if (!paymentRequest?.id || !paymentRequest.url) {
      this.logger.error('Stitch did not return a payment request ID and URL.');
      throw new ServiceUnavailableException(
        'Stitch could not start this payment. Please try again later.',
      );
    }

    let paymentUrl: URL;
    try {
      paymentUrl = new URL(paymentRequest.url);
    } catch {
      this.logger.error('Stitch returned an invalid payment URL.');
      throw new ServiceUnavailableException(
        'Stitch returned an invalid payment link.',
      );
    }
    paymentUrl.searchParams.set('redirect_uri', redirectUri);

    return {
      paymentRequestId: paymentRequest.id,
      paymentUrl: paymentUrl.toString(),
    };
  }

  verifyWebhook(
    rawBody: Buffer,
    headers: {
      'svix-id': string;
      'svix-signature': string;
      'svix-timestamp': string;
    },
  ): Record<string, unknown> {
    const secret = process.env.STITCH_WEBHOOK_SECRET?.trim();
    if (!secret) {
      throw new ServiceUnavailableException(
        'Stitch webhook verification is not configured.',
      );
    }

    try {
      const event = new Webhook(secret).verify(rawBody, headers);
      if (!event || typeof event !== 'object' || Array.isArray(event)) {
        throw new BadRequestException('Invalid Stitch webhook payload.');
      }
      return event as Record<string, unknown>;
    } catch {
      throw new BadRequestException(
        'Stitch webhook signature verification failed.',
      );
    }
  }

  private async graphql<T>(
    query: string,
    variables: Record<string, unknown>,
  ): Promise<T> {
    const token = await this.getAccessToken();
    let response: Response;
    try {
      response = await fetch('https://api.stitch.money/graphql', {
        method: 'POST',
        headers: {
          authorization: `Bearer ${token}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify({ query, variables }),
        signal: AbortSignal.timeout(10_000),
      });
    } catch (error) {
      this.logger.error(
        `Stitch API request failed: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      throw new ServiceUnavailableException(
        'Stitch payment service is temporarily unavailable.',
      );
    }

    const body: unknown = await response.json().catch(() => null);
    if (
      !response.ok ||
      !isRecord(body) ||
      !isRecord(body.data) ||
      Array.isArray(body.errors)
    ) {
      this.logger.error(
        `Stitch API returned an unsuccessful response (HTTP ${response.status}).`,
      );
      throw new ServiceUnavailableException(
        'Stitch could not process this payment request.',
      );
    }

    return body.data as T;
  }

  private async getAccessToken(): Promise<string> {
    if (this.accessToken && Date.now() < this.accessTokenExpiresAt) {
      return this.accessToken;
    }

    const clientId = process.env.STITCH_CLIENT_ID?.trim();
    const clientSecret = process.env.STITCH_CLIENT_SECRET?.trim();
    if (!clientId || !clientSecret) {
      throw new ServiceUnavailableException(
        'Stitch payment credentials are not configured.',
      );
    }

    const body = new URLSearchParams({
      grant_type: 'client_credentials',
      client_id: clientId,
      audience: 'https://secure.stitch.money/connect/token',
      scope: 'client_paymentrequest',
      client_secret: clientSecret,
    });

    let response: Response;
    try {
      response = await fetch('https://secure.stitch.money/connect/token', {
        method: 'POST',
        headers: { 'content-type': 'application/x-www-form-urlencoded' },
        body,
        signal: AbortSignal.timeout(10_000),
      });
    } catch (error) {
      this.logger.error(
        `Stitch token request failed: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      throw new ServiceUnavailableException(
        'Stitch payment service is temporarily unavailable.',
      );
    }

    const tokenResponse: unknown = await response.json().catch(() => null);
    if (
      !response.ok ||
      !isRecord(tokenResponse) ||
      typeof tokenResponse.access_token !== 'string' ||
      typeof tokenResponse.expires_in !== 'number'
    ) {
      this.logger.error(
        `Stitch token request was rejected (HTTP ${response.status}).`,
      );
      throw new ServiceUnavailableException(
        'Stitch credentials could not be verified.',
      );
    }

    this.accessToken = tokenResponse.access_token;
    this.accessTokenExpiresAt =
      Date.now() + Math.max(0, tokenResponse.expires_in - 60) * 1000;
    return this.accessToken;
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}
