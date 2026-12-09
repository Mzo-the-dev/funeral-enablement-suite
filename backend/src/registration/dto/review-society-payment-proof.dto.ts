import { IsIn, IsOptional, IsString, MaxLength } from 'class-validator';

export class ReviewSocietyPaymentProofDto {
  @IsIn(['approve', 'reject'])
  decision!: 'approve' | 'reject';

  @IsOptional()
  @IsString()
  @MaxLength(500)
  note?: string;
}
