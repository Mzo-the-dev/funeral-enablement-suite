import {
  BadRequestException,
  Injectable,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';

import { getPaystackEnvironment } from './paystack-contribution-config';

interface PaystackBank {
  name: string;
  code: string;
}

@Injectable()
export class PaystackContributionGatewayService {
  private readonly logger = new Logger(PaystackContributionGatewayService.name);

  getEnvironment(): 'test' | 'live' {
    const environment = getPaystackEnvironment();
    if (!environment) {
      throw new ServiceUnavailableException(
        'Configure a valid Paystack test or live secret key before enabling contributions.',
      );
    }
    return environment;
  }

  async initializeContribution(input: {
    amountMinor: number;
    callbackUrl: string;
    customerEmail: string;
    contributionId: string;
    memberId: string;
    reference: string;
    societyId: string;
    subaccountCode: string;
  }): Promise<{ authorizationUrl: string; reference: string }> {
    const body = await this.request('/transaction/initialize', {
      method: 'POST',
      body: {
        email: input.customerEmail,
        amount: input.amountMinor,
        currency: 'ZAR',
        reference: input.reference,
        callback_url: input.callbackUrl,
        subaccount: input.subaccountCode,
        bearer: 'subaccount',
        metadata: {
          payment_type: 'society_contribution',
          society_id: input.societyId,
          member_id: input.memberId,
          contribution_id: input.contributionId,
        },
      },
    });

    if (
      !isRecord(body.data) ||
      typeof body.data.authorization_url !== 'string' ||
      body.data.reference !== input.reference
    ) {
      throw new ServiceUnavailableException(
        'Paystack did not return a valid contribution checkout link.',
      );
    }

    let authorizationUrl: URL;
    try {
      authorizationUrl = new URL(body.data.authorization_url);
    } catch {
      throw new ServiceUnavailableException(
        'Paystack returned an invalid contribution checkout link.',
      );
    }
    if (
      authorizationUrl.protocol !== 'https:' ||
      authorizationUrl.hostname !== 'checkout.paystack.com'
    ) {
      throw new ServiceUnavailableException(
        'Paystack returned an invalid contribution checkout link.',
      );
    }

    return {
      authorizationUrl: authorizationUrl.toString(),
      reference: input.reference,
    };
  }

  async findSettlementBankCode(bankName: string): Promise<string> {
    const body = await this.request(
      '/bank?country=south%20africa&perPage=100',
      { method: 'GET' },
    );
    if (!Array.isArray(body.data)) {
      throw new ServiceUnavailableException(
        'Paystack did not return its South African bank list.',
      );
    }

    const banks = body.data.filter(
      (item): item is Record<string, unknown> =>
        isRecord(item) &&
        typeof item.name === 'string' &&
        typeof item.code === 'string',
    );
    const possibleNames = bankNameAliases(bankName);
    const matches = banks.filter((bank) =>
      possibleNames.includes(normalizeBankName(String(bank.name))),
    );
    if (matches.length !== 1) {
      throw new BadRequestException(
        matches.length === 0
          ? `Paystack does not list a matching South African bank for "${bankName}". Confirm the bank details and use a supported bank.`
          : `The saved bank name "${bankName}" matches multiple Paystack banks. Update it to an unambiguous bank name first.`,
      );
    }

    return String(matches[0].code);
  }

  async createSubaccount(input: {
    accountNumber: string;
    bankCode: string;
    businessName: string;
    societyCode: string;
  }): Promise<{ code: string; active: boolean }> {
    let body: Record<string, unknown>;
    try {
      body = await this.request('/subaccount', {
        method: 'POST',
        body: {
          business_name: input.businessName,
          settlement_bank: input.bankCode,
          account_number: input.accountNumber,
          percentage_charge: 0,
          description: `Funeral Spaces Society ${input.societyCode}`,
        },
      });
    } catch (error) {
      if (error instanceof PaystackApiRejectionError) throw error;
      throw new PaystackSubaccountOutcomeUnknownError();
    }

    if (
      !isRecord(body.data) ||
      typeof body.data.subaccount_code !== 'string' ||
      typeof body.data.active !== 'boolean'
    ) {
      throw new PaystackSubaccountOutcomeUnknownError();
    }

    return {
      code: body.data.subaccount_code,
      active: body.data.active,
    };
  }

  private async request(
    path: string,
    input: { method: 'GET' | 'POST'; body?: Record<string, unknown> },
  ): Promise<Record<string, unknown>> {
    const secretKey = process.env.PAYSTACK_SECRET_KEY?.trim();
    if (!secretKey || !getPaystackEnvironment()) {
      throw new ServiceUnavailableException(
        'Paystack payment credentials are not configured.',
      );
    }

    let response: Response;
    try {
      response = await fetch(`https://api.paystack.co${path}`, {
        method: input.method,
        headers: {
          authorization: `Bearer ${secretKey}`,
          'content-type': 'application/json',
        },
        ...(input.body ? { body: JSON.stringify(input.body) } : {}),
        signal: AbortSignal.timeout(10_000),
      });
    } catch (error) {
      this.logger.error(
        `Paystack API request failed: ${error instanceof Error ? error.message : 'unknown error'}`,
      );
      throw new ServiceUnavailableException(
        'Paystack is temporarily unavailable. Please try again later.',
      );
    }

    const payload: unknown = await response.json().catch(() => null);
    if (!response.ok) {
      this.logger.error(
        `Paystack API request was unsuccessful (HTTP ${response.status}).`,
      );
      if (input.method === 'POST' && path === '/subaccount') {
        if (response.status >= 500) {
          throw new PaystackSubaccountOutcomeUnknownError();
        }
        throw new PaystackApiRejectionError();
      }
      throw new ServiceUnavailableException(
        'Paystack could not complete the request.',
      );
    }
    if (!isRecord(payload) || payload.status !== true) {
      this.logger.error(
        `Paystack API returned an invalid success response (HTTP ${response.status}).`,
      );
      if (input.method === 'POST' && path === '/subaccount') {
        if (isRecord(payload) && payload.status === false) {
          throw new PaystackApiRejectionError();
        }
        throw new PaystackSubaccountOutcomeUnknownError();
      }
      throw new ServiceUnavailableException(
        'Paystack could not complete the request.',
      );
    }
    return payload;
  }
}

export class PaystackApiRejectionError extends ServiceUnavailableException {
  constructor() {
    super('Paystack declined the Society subaccount request.');
  }
}

export class PaystackSubaccountOutcomeUnknownError extends Error {
  constructor() {
    super('Paystack subaccount creation outcome is unknown.');
  }
}

function bankNameAliases(bankName: string): string[] {
  const normalized = normalizeBankName(bankName);
  const aliases: Record<string, string[]> = {
    fnbfirstrand: ['firstnational'],
    firstnational: ['firstnational'],
    fnb: ['firstnational'],
    firstrand: ['firstrand'],
    gotyme: ['gotyme', 'tyme'],
    tyme: ['gotyme', 'tyme'],
    standard: ['standard'],
    absa: ['absa'],
    nedbank: ['nedbank'],
    capitec: ['capitec'],
  };
  return aliases[normalized] ?? [normalized];
}

function normalizeBankName(value: string): string {
  return value
    .toLowerCase()
    .replace(/\(formerly[^)]*\)/g, '')
    .replace(/south africa|johannesburg branch|bank|mutual|limited|ltd/g, '')
    .replace(/[^a-z0-9]/g, '');
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}
