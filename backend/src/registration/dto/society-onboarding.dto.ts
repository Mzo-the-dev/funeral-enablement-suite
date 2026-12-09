import { Type } from 'class-transformer';
import {
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsDateString,
  IsEmail,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';

class SocietyAddressDto {
  @IsOptional()
  @IsString()
  @MaxLength(200)
  line1?: string;

  @IsOptional()
  @IsString()
  @MaxLength(200)
  line2?: string;

  @IsOptional()
  @IsString()
  @MaxLength(120)
  locality?: string;

  @IsOptional()
  @IsString()
  @MaxLength(120)
  province?: string;

  @IsOptional()
  @IsString()
  @MaxLength(16)
  postalCode?: string;

  @IsOptional()
  @IsString()
  @Matches(/^[A-Za-z]{2}$/)
  countryCode?: string;
}

class SocietyRegisteredDetailsDto {
  @IsOptional()
  @IsString()
  @MaxLength(80)
  registrationNumber?: string;

  @IsOptional()
  @IsString()
  @MaxLength(160)
  contactPersonName?: string;

  @IsOptional()
  @IsEmail()
  @MaxLength(254)
  contactEmail?: string;

  @IsOptional()
  @IsString()
  @Matches(/^\+?[0-9 ()-]{7,32}$/)
  contactPhone?: string;

  @ValidateNested()
  @Type(() => SocietyAddressDto)
  physicalAddress!: SocietyAddressDto;

  @IsBoolean()
  postalAddressSameAsPhysical!: boolean;

  @ValidateNested()
  @Type(() => SocietyAddressDto)
  postalAddress!: SocietyAddressDto;
}

class SocietyReceivingAccountDto {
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
  @Matches(/^[0-9]+$/)
  accountNumber!: string;

  @IsOptional()
  @IsString()
  @Matches(/^[A-Za-z0-9 -]{3,12}$/)
  branchCode?: string;
}

class SocietyOfficeHolderDto {
  @IsString()
  @MinLength(1)
  @MaxLength(80)
  memberNumber!: string;

  @IsString()
  @MinLength(1)
  @MaxLength(120)
  givenName!: string;

  @IsString()
  @MinLength(1)
  @MaxLength(120)
  surname!: string;

  @IsDateString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  joinedAt!: string;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayUnique()
  @IsString({ each: true })
  roleCodes!: string[];
}

export class SocietyOnboardingDto {
  @IsString()
  @MinLength(3)
  @MaxLength(80)
  @Matches(/^[A-Za-z0-9-]+$/)
  societyCode!: string;

  @IsString()
  @MinLength(1)
  @MaxLength(160)
  societyName!: string;

  @ValidateNested()
  @Type(() => SocietyRegisteredDetailsDto)
  registeredDetails!: SocietyRegisteredDetailsDto;

  @IsString()
  @MinLength(1)
  @MaxLength(160)
  spaceName!: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  publicDescription?: string;

  @IsBoolean()
  isDiscoverable!: boolean;

  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(1000000)
  monthlyContributionAmount!: number;

  @IsNumber({ maxDecimalPlaces: 2 })
  @Min(0)
  @Max(1000000)
  joiningFeeAmount!: number;

  @IsDateString()
  @Matches(/^\d{4}-\d{2}-\d{2}$/)
  feesEffectiveFrom!: string;

  @ValidateNested()
  @Type(() => SocietyReceivingAccountDto)
  receivingAccount!: SocietyReceivingAccountDto;

  @IsArray()
  @ArrayMinSize(1)
  @ValidateNested({ each: true })
  @Type(() => SocietyOfficeHolderDto)
  officeHolders!: SocietyOfficeHolderDto[];

  @IsString()
  @MinLength(10)
  @MaxLength(500)
  reason!: string;
}

export class ActivateSocietyOnboardingDto {
  @IsString()
  @MinLength(10)
  @MaxLength(500)
  reason!: string;
}
