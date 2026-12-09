import { IsIn, IsString, MaxLength, MinLength } from 'class-validator';

export class RegisterPushDeviceDto {
  @IsString()
  @MinLength(1)
  @MaxLength(4096)
  installationId!: string;

  @IsIn(['android', 'ios'])
  platform!: 'android' | 'ios';
}
