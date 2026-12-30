import { IsBoolean, Equals } from 'class-validator';

export class ConfirmPaystackSubaccountDto {
  @IsBoolean()
  @Equals(true)
  confirmBankAccount!: boolean;
}
