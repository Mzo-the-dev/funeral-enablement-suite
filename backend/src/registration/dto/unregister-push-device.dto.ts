import { IsString, MaxLength, MinLength } from 'class-validator';

export class UnregisterPushDeviceDto {
  @IsString()
  @MinLength(1)
  @MaxLength(4096)
  installationId!: string;
}
