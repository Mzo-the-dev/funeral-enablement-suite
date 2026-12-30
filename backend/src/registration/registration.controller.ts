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
  RawBodyRequest,
  Req,
  Query,
} from '@nestjs/common';
import type { Request } from 'express';
import { Throttle } from '@nestjs/throttler';

import { DatabaseService } from '../database/database.service';
import { LoginDto } from './dto/login.dto';
import { LogoutDto } from './dto/logout.dto';
import { RegisterDto } from './dto/register.dto';
import { RequestPasswordResetDto } from './dto/request-password-reset.dto';
import { ConfirmPasswordResetDto } from './dto/confirm-password-reset.dto';
import { RegisterPushDeviceDto } from './dto/register-push-device.dto';
import { UnregisterPushDeviceDto } from './dto/unregister-push-device.dto';
import { CreateCoveredLifeDto } from './dto/create-covered-life.dto';
import { CreateFuneralCaseDto } from './dto/create-funeral-case.dto';
import { CreateSocietyMemberDto } from './dto/create-society-member.dto';
import { SocietyMembershipRequestDto } from './dto/society-membership-request.dto';
import { UpdateCoveredLifeDto } from './dto/update-covered-life.dto';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpdateSocietyMemberDto } from './dto/update-society-member.dto';
import { PlatformAdminLinkDto } from './dto/platform-admin-link.dto';
import { PlatformAdminLinkPreviewDto } from './dto/platform-admin-link-preview.dto';
import { VerifyRegistrationDto } from './dto/verify-registration.dto';
import { RegistrationService } from './registration.service';
import { SocietyPaymentsService } from './society-payments.service';
import { InitiateSocietyPaymentDto } from './dto/initiate-society-payment.dto';
import { ReviewSocietyPaymentProofDto } from './dto/review-society-payment-proof.dto';
import { SubmitSocietyPaymentProofDto } from './dto/submit-society-payment-proof.dto';
import { UpdateSocietyPaymentAccountDto } from './dto/update-society-payment-account.dto';
import {
  ActivateSocietyOnboardingDto,
  SocietyOnboardingDto,
  StartSocietySubscriptionCheckoutDto,
  UpdateSocietyOnboardingContactEmailDto,
  UpdateSocietyContributionDueDayDto,
  UpdateSocietyOnboardingMemberNumberDto,
} from './dto/society-onboarding.dto';
import { SocietyOnboardingService } from './society-onboarding.service';
import { SocietySubscriptionService } from './society-subscription.service';

@Controller()
export class RegistrationController {
  constructor(
    private readonly database: DatabaseService,
    private readonly registrations: RegistrationService,
    private readonly societyPayments: SocietyPaymentsService,
    private readonly societyOnboarding: SocietyOnboardingService,
    private readonly societySubscriptions: SocietySubscriptionService,
  ) {}

  @Get('health')
  async health(): Promise<{ status: string; database: string }> {
    await this.database.query('SELECT 1');
    return { status: 'ok', database: 'connected' };
  }

  @Post('registrations')
  register(@Body() body: RegisterDto): Promise<Record<string, unknown>> {
    return this.registrations.register(body);
  }

  @Post('registrations/verify')
  verify(@Body() body: VerifyRegistrationDto): Promise<{ status: string; message: string }> {
    return this.registrations.verify(body);
  }

  @Post('sessions')
  login(@Body() body: LoginDto): Promise<{ sessionToken: string; expiresAt: Date }> {
    return this.registrations.login(body);
  }

  @Post('password-resets')
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  requestPasswordReset(
    @Body() body: RequestPasswordResetDto,
  ): Promise<{ status: string; message: string; otpForDevelopment?: string }> {
    return this.registrations.requestPasswordReset(body);
  }

  @Post('password-resets/confirm')
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  confirmPasswordReset(
    @Body() body: ConfirmPasswordResetDto,
  ): Promise<{ status: string; message: string }> {
    return this.registrations.confirmPasswordReset(body);
  }

  @Post('sessions/logout')
  logout(@Body() body: LogoutDto): Promise<{ status: string }> {
    return this.registrations.logout(body.sessionToken);
  }

  @Get('users/me/profile')
  myProfile(@Headers('authorization') authorization?: string): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.getMyProfile(sessionToken);
  }

  @Get('users/me/pending-space-request')
  pendingSpaceRequest(
    @Headers('authorization') authorization?: string,
  ): Promise<{ space: Record<string, unknown> | null }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.getPendingSocietySpaceRequest(sessionToken);
  }

  @Post('users/me/push-devices')
  registerPushDevice(
    @Body() body: RegisterPushDeviceDto,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.registerPushDevice(sessionToken, body);
  }

  @Post('users/me/push-devices/unregister')
  unregisterPushDevice(
    @Body() body: UnregisterPushDeviceDto,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.unregisterPushDevice(
      sessionToken,
      body.installationId,
    );
  }

  @Post('users/me/profile')
  updateMyProfile(
    @Body() body: UpdateProfileDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.updateMyProfile(sessionToken, body);
  }

  @Post('platform-admin/member-link-preview')
  previewPlatformAdminMemberLink(
    @Body() body: PlatformAdminLinkPreviewDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.previewPlatformAdminMemberLink(sessionToken, body);
  }

  @Post('platform-admin/member-links')
  repairPlatformAdminMemberLink(
    @Body() body: PlatformAdminLinkDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.repairPlatformAdminMemberLink(sessionToken, body);
  }

  @Get('platform-admin/society-onboarding/roles')
  platformAdminSocietyOfficeRoles(
    @Headers('authorization') authorization?: string,
  ): Promise<{ role_code: string; display_name: string }[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.listOfficeRoles(sessionToken);
  }

  @Get('platform-admin/societies')
  platformAdminManagedSocieties(
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.listManagedSocieties(sessionToken);
  }

  @Get('platform-admin/societies/onboarding')
  platformAdminOnboardingSocieties(
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.listOnboardingSocieties(sessionToken);
  }

  @Get('platform-admin/societies/subscriptions/past-due')
  platformAdminPastDueSocietySubscriptions(
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.listPastDueSubscriptions(sessionToken);
  }

  @Post('platform-admin/societies')
  platformAdminCreateSociety(
    @Body() body: SocietyOnboardingDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.createSociety(sessionToken, body);
  }

  @Post('platform-admin/societies/:societyId/contact-email')
  platformAdminUpdateSocietyContactEmail(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Body() body: UpdateSocietyOnboardingContactEmailDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.updateContactEmail(
      sessionToken,
      societyId,
      body,
    );
  }

  @Post(
    'platform-admin/societies/:societyId/members/:memberId/member-number',
  )
  platformAdminUpdateOnboardingMemberNumber(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Param('memberId', ParseUUIDPipe) memberId: string,
    @Body() body: UpdateSocietyOnboardingMemberNumberDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.updateMemberNumber(
      sessionToken,
      societyId,
      memberId,
      body,
    );
  }

  @Post('platform-admin/societies/:societyId/contribution-due-day')
  platformAdminUpdateContributionDueDay(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Body() body: UpdateSocietyContributionDueDayDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.updateContributionDueDay(
      sessionToken,
      societyId,
      body,
    );
  }

  @Post('platform-admin/societies/:societyId/activate')
  platformAdminActivateSociety(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Body() body: ActivateSocietyOnboardingDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyOnboarding.activateSociety(
      sessionToken,
      societyId,
      body,
    );
  }

  @Post('platform-admin/societies/:societyId/subscription-checkout')
  platformAdminStartSocietySubscriptionCheckout(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Body() body: StartSocietySubscriptionCheckoutDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societySubscriptions.startCheckout(
      sessionToken,
      societyId,
      body.billingInterval,
    );
  }

  @Post('platform-admin/societies/:societyId/subscription-verify')
  platformAdminVerifySocietySubscription(
    @Param('societyId', ParseUUIDPipe) societyId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societySubscriptions.verifyPendingCheckout(
      sessionToken,
      societyId,
    );
  }

  @Get('spaces/types')
  spaceTypes(): Promise<{ code: string; display_name: string }[]> {
    return this.registrations.listSpaceTypes();
  }

  @Get('spaces/discoverable')
  discoverableSpaces(): Promise<{
    space_id: string;
    display_name: string;
    space_code: string;
    public_description: string | null;
  }[]> {
    return this.registrations.listDiscoverableSpaces();
  }

  @Get('spaces/mine')
  mySpaces(@Headers('authorization') authorization?: string): Promise<{
    space_id: string;
    display_name: string;
    society_name: string;
    space_code: string;
    role_code: string;
    member_number: string | null;
    joined_at: string | null;
    covered_life_count: number;
  }[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.listMySpaces(sessionToken);
  }

  @Get('spaces/:spaceId/dashboard')
  societyDashboard(
    @Param('spaceId') spaceId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.getSocietyDashboard(spaceId, sessionToken);
  }

  @Get('spaces/:spaceId/members')
  activeSocietyMembers(
    @Param('spaceId') spaceId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.listActiveSocietyMembers(spaceId, sessionToken);
  }

  @Get('spaces/:spaceId/covered-lives')
  myCoveredLives(
    @Param('spaceId') spaceId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.getMyCoveredLives(spaceId, sessionToken);
  }

  @Post('spaces/:spaceId/covered-lives')
  createMyCoveredLife(
    @Param('spaceId') spaceId: string,
    @Body() body: CreateCoveredLifeDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.createCoveredLife(spaceId, undefined, sessionToken, body);
  }

  @Get('spaces/:spaceId/members/:memberId')
    societyMember(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.getSocietyMember(spaceId, memberId, sessionToken);
    }

    @Get('spaces/:spaceId/members/:memberId/history')
    societyMemberHistory(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>[]> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.getSocietyMemberHistory(spaceId, memberId, sessionToken);
    }

    @Post('spaces/:spaceId/members')
    createSocietyMember(
      @Param('spaceId') spaceId: string,
      @Body() body: CreateSocietyMemberDto,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.createSocietyMember(spaceId, sessionToken, body);
    }

    @Post('spaces/:spaceId/members/:memberId/update')
    updateSocietyMember(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Body() body: UpdateSocietyMemberDto,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.updateSocietyMember(spaceId, memberId, sessionToken, body);
    }

    @Post('spaces/:spaceId/members/:memberId/deactivate')
    deactivateSocietyMember(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Headers('authorization') authorization?: string,
    ): Promise<{ status: string }> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.deactivateSocietyMember(spaceId, memberId, sessionToken);
    }

    @Post('spaces/:spaceId/members/:memberId/covered-lives')
    createCoveredLife(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Body() body: CreateCoveredLifeDto,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.createCoveredLife(spaceId, memberId, sessionToken, body);
    }

    @Post('spaces/:spaceId/members/:memberId/covered-lives/:coveredLifeId/update')
    updateCoveredLife(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Param('coveredLifeId') coveredLifeId: string,
      @Body() body: UpdateCoveredLifeDto,
      @Headers('authorization') authorization?: string,
    ): Promise<Record<string, unknown>> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.updateCoveredLife(spaceId, memberId, coveredLifeId, sessionToken, body);
    }

    @Post('spaces/:spaceId/members/:memberId/covered-lives/:coveredLifeId/deactivate')
    deactivateCoveredLife(
      @Param('spaceId') spaceId: string,
      @Param('memberId') memberId: string,
      @Param('coveredLifeId') coveredLifeId: string,
      @Headers('authorization') authorization?: string,
    ): Promise<{ status: string }> {
      const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
      return this.registrations.deactivateCoveredLife(spaceId, memberId, coveredLifeId, sessionToken);
    }

  @Post('spaces/:spaceId/join-requests')
  requestSocietyMembership(
    @Param('spaceId') spaceId: string,
    @Body() body: SocietyMembershipRequestDto,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string; pushNotificationStatus: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.submitSocietyMembershipRequest(spaceId, sessionToken, body.memberNumber);
  }

  @Post('spaces/:spaceId/membership-requests/:requestId/approve')
  approveMembershipRequest(
    @Param('spaceId') spaceId: string,
    @Param('requestId') requestId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.approveSocietyMembershipRequest(spaceId, requestId, sessionToken);
  }

  @Post('spaces/:spaceId/funeral-cases/:caseId/approve')
  approveFuneralCase(
    @Param('spaceId') spaceId: string,
    @Param('caseId') caseId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.approveFuneralCase(spaceId, caseId, sessionToken);
  }

  @Post('spaces/:spaceId/funeral-cases/:caseId/complete-payout')
  completeFuneralCasePayout(
    @Param('spaceId') spaceId: string,
    @Param('caseId') caseId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.completeFuneralCasePayout(spaceId, caseId, sessionToken);
  }

  @Post('spaces/:spaceId/funeral-cases')
  registerFuneralCase(
    @Param('spaceId') spaceId: string,
    @Body() body: CreateFuneralCaseDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.registrations.registerFuneralCase(spaceId, sessionToken, body);
  }

  @Get('spaces/:spaceId/payment-details')
  societyPaymentDetails(
    @Param('spaceId') spaceId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.getPaymentDetails(spaceId, sessionToken);
  }

  @Post('spaces/:spaceId/payment-details')
  updateSocietyPaymentDetails(
    @Param('spaceId') spaceId: string,
    @Body() body: UpdateSocietyPaymentAccountDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.updatePaymentAccount(
      spaceId,
      sessionToken,
      body,
    );
  }

  @Post('spaces/:spaceId/payment-proofs')
  submitSocietyPaymentProof(
    @Param('spaceId') spaceId: string,
    @Body() body: SubmitSocietyPaymentProofDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.submitPaymentProof(
      spaceId,
      sessionToken,
      body,
    );
  }

  @Get('spaces/:spaceId/payment-proofs/pending')
  pendingSocietyPaymentProofs(
    @Param('spaceId') spaceId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>[]> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.listPendingProofs(spaceId, sessionToken);
  }

  @Get('spaces/:spaceId/payment-proofs/:proofId/image')
  societyPaymentProofImage(
    @Param('spaceId') spaceId: string,
    @Param('proofId') proofId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.getPaymentProofImage(
      spaceId,
      proofId,
      sessionToken,
    );
  }

  @Post('spaces/:spaceId/payment-proofs/:proofId/review')
  reviewSocietyPaymentProof(
    @Param('spaceId') spaceId: string,
    @Param('proofId') proofId: string,
    @Body() body: ReviewSocietyPaymentProofDto,
    @Headers('authorization') authorization?: string,
  ): Promise<{ status: string }> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.reviewPaymentProof(
      spaceId,
      proofId,
      sessionToken,
      body,
    );
  }

  @Post('spaces/:spaceId/payments')
  initiateSocietyPayment(
    @Param('spaceId') spaceId: string,
    @Body() body: InitiateSocietyPaymentDto,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.initiatePayment(
      spaceId,
      sessionToken,
      body,
    );
  }

  @Get('spaces/:spaceId/payments/:paymentAttemptId')
  societyPaymentStatus(
    @Param('spaceId') spaceId: string,
    @Param('paymentAttemptId') paymentAttemptId: string,
    @Headers('authorization') authorization?: string,
  ): Promise<Record<string, unknown>> {
    const sessionToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
    return this.societyPayments.getPaymentStatus(
      spaceId,
      paymentAttemptId,
      sessionToken,
    );
  }

  @Post('webhooks/stitch')
  @Throttle({ default: { limit: 100, ttl: 60_000 } })
  stitchPaymentWebhook(
    @Req() request: RawBodyRequest<Request>,
    @Headers('svix-id') eventId?: string,
    @Headers('svix-signature') signature?: string,
    @Headers('svix-timestamp') timestamp?: string,
  ): Promise<{ status: string }> {
    if (!request.rawBody || !eventId || !signature || !timestamp) {
      throw new BadRequestException('Stitch webhook headers or body are missing.');
    }
    return this.societyPayments.handleStitchWebhook(request.rawBody, {
      'svix-id': eventId,
      'svix-signature': signature,
      'svix-timestamp': timestamp,
    });
  }

  @Get('webhooks/paystack/callback')
  @Header('Content-Type', 'text/plain; charset=utf-8')
  @Header('Cache-Control', 'no-store')
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
  async paystackCheckoutCallback(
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
    const result = await this.societySubscriptions.verifyCheckoutCallback(
      reference ?? transactionReference,
    );
    return result.status === 'success'
      ? 'Payment verified. You can now return to the Funeral Spaces app.'
      : 'Payment has not been confirmed yet. You can return to the app and check again.';
  }
}
