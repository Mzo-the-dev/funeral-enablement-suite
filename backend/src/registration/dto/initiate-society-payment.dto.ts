import { IsUUID } from 'class-validator';

export class InitiateSocietyPaymentDto {
  @IsUUID()
  contributionId!: string;
}
