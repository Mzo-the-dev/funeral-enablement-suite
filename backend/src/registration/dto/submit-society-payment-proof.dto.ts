import { IsBase64, IsIn, IsNumber, IsUUID, Max, MaxLength, Min } from 'class-validator';

export class SubmitSocietyPaymentProofDto {
  @IsUUID()
  contributionId!: string;

  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0.01)
  @Max(1000000)
  amount!: number;

  @IsBase64()
  @MaxLength(6990508)
  imageBase64!: string;

  @IsIn(['image/jpeg', 'image/png', 'image/webp'])
  imageMimeType!: string;
}
