import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Header,
  Headers,
  Param,
  ParseUUIDPipe,
  Post,
  Query,
  RawBodyRequest,
  Req,
} from '@nestjs/common';
import type { Request } from 'express';
import { Throttle } from '@nestjs/throttler';

import { ConfirmPaystackSubaccountDto } from './dto/confirm-paystack-subaccount.dto';
import { InitiateSocietyPaymentDto } from './dto/initiate-society-payment.dto';
import { PaystackContributionService } from './paystack-contribution.service';

@Controller()
export class PaystackContributionController {
  constructor(
    private readonly contributions: PaystackContributionService,
  ) {}

  @Post('spaces/:spaceId/payments/paystack')
  initiateContributionPayment(
    @Param('spaceId') spaceId: string,
    @Body() body: InitiateSocietyPaymentDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    return this.contributions.initiatePayment(
      spaceId,
      readSessionToken(authorization),
      body,
    );
  }

  @Post('spaces/:spaceId/payments/paystack/:paymentAttemptId/verify')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  refreshContributionPayment(
    @Param('spaceId') spaceId: string,
    @Param('paymentAttemptId', ParseUUIDPipe) paymentAttemptId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    return this.contributions.refreshPaymentStatus(
      spaceId,
      paymentAttemptId,
      readSessionToken(authorization),
    );
  }

  @Get('platform-admin/societies/:societyId/paystack-subaccount')
  paystackSubaccountDetails(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    return this.contributions.getSubaccountDetails(
      readSessionToken(authorization),
      societyId,
    );
  }

  @Post('platform-admin/societies/:societyId/paystack-subaccount')
  provisionPaystackSubaccount(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Body() body: ConfirmPaystackSubaccountDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    return this.contributions.provisionSubaccount(
      readSessionToken(authorization),
      societyId,
      body.confirmBankAccount,
    );
  }

  @Post('webhooks/paystack')
  @Throttle({ default: { limit: 100, ttl: 60_000 } })
  paystackWebhook(
    @Req() request: RawBodyRequest<Request>,
    @Headers('x-paystack-signature') signature?: string,
  ): Promise<{ status: string }> {
    if (!request.rawBody || !signature) {
      throw new BadRequestException(
        'Paystack webhook signature or body is missing.',
      );
    }
    return this.contributions.handleWebhook(request.rawBody, signature);
  }

  @Get('webhooks/paystack/contribution-callback')
  @Header('Content-Type', 'text/plain; charset=utf-8')
  @Header('Cache-Control', 'no-store')
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
  async paystackContributionCallback(
    @Query('reference') reference?: string,
    @Query('trxref') transactionReference?: string,
  ): Promise<string> {
    if (
      reference &&
      transactionReference &&
      reference !== transactionReference
    ) {
      throw new BadRequestException(
        'The Paystack callback references do not match.',
      );
    }
    const result = await this.contributions.verifyCallback(
      reference ?? transactionReference,
    );
    return result.status === 'received' ||
      result.status === 'received_unapplied'
      ? 'Payment verified. You can now return to the Funeral Spaces app.'
      : 'Payment has not been confirmed yet. You can return to the app and check again.';
  }
}

function readSessionToken(authorization?: string): string | undefined {
  return authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
}
