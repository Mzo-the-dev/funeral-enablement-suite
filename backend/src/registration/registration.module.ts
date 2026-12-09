import { Module } from '@nestjs/common';

import { RegistrationController } from './registration.controller';
import { PushNotificationService } from './push-notification.service';
import { RegistrationService } from './registration.service';
import { SocietyPaymentsService } from './society-payments.service';
import { StitchPaymentService } from './stitch-payment.service';
import { SocietyOnboardingService } from './society-onboarding.service';

@Module({
  controllers: [RegistrationController],
  providers: [
    RegistrationService,
    PushNotificationService,
    SocietyPaymentsService,
    StitchPaymentService,
    SocietyOnboardingService,
  ],
})
export class RegistrationModule {}
