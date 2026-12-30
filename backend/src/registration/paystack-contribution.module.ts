import { Module } from '@nestjs/common';

import { RegistrationModule } from './registration.module';
import { PaystackContributionController } from './paystack-contribution.controller';
import { PaystackContributionGatewayService } from './paystack-contribution-gateway.service';
import { PaystackContributionService } from './paystack-contribution.service';

@Module({
  imports: [RegistrationModule],
  controllers: [PaystackContributionController],
  providers: [
    PaystackContributionGatewayService,
    PaystackContributionService,
  ],
})
export class PaystackContributionModule {}
