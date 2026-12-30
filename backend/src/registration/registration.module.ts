import { Module } from '@nestjs/common';

import { RegistrationController } from './registration.controller';
import { PushNotificationService } from './push-notification.service';
import { RegistrationService } from './registration.service';
import { SocietyPaymentsService } from './society-payments.service';
import { StitchPaymentService } from './stitch-payment.service';
import { SocietyOnboardingService } from './society-onboarding.service';
import { PaystackPaymentService } from './paystack-payment.service';
import { SocietySubscriptionService } from './society-subscription.service';
import { SocietyContributionGenerationService } from './society-contribution-generation.service';

@Module({
  controllers: [RegistrationController],
  providers: [
    RegistrationService,
    PushNotificationService,
    SocietyPaymentsService,
    StitchPaymentService,
    SocietyOnboardingService,
    PaystackPaymentService,
    SocietySubscriptionService,
    SocietyContributionGenerationService,
  ],
  exports: [
    RegistrationService,
    SocietyPaymentsService,
    PaystackPaymentService,
    SocietySubscriptionService,
  ],
})
export class RegistrationModule {}
