import { IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export class UpdateSocietyPaymentAccountDto {
  @IsString()
  @MinLength(1)
  @MaxLength(120)
  bankName!: string;

  @IsString()
  @MinLength(1)
  @MaxLength(160)
  accountName!: string;

  @IsString()
  @MinLength(4)
  @MaxLength(34)
  accountNumber!: string;

  @IsOptional()
  @IsString()
  @MaxLength(12)
  branchCode?: string;
}
