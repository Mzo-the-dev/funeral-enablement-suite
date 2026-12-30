import {
  Injectable,
  Logger,
  OnApplicationShutdown,
  OnModuleInit,
} from '@nestjs/common';

import { DatabaseService } from '../database/database.service';

@Injectable()
export class SocietyContributionGenerationService
  implements OnModuleInit, OnApplicationShutdown
{
  private readonly logger = new Logger(
    SocietyContributionGenerationService.name,
  );
  private timer: NodeJS.Timeout | undefined;

  constructor(private readonly database: DatabaseService) {}

  async onModuleInit(): Promise<void> {
    await this.generateDueContributions();
    this.timer = setInterval(
      () => void this.generateDueContributions(),
      24 * 60 * 60 * 1000,
    );
    this.timer.unref();
  }

  onApplicationShutdown(): void {
    if (this.timer) clearInterval(this.timer);
  }

  private async generateDueContributions(): Promise<void> {
    try {
      const result = await this.database.query(
        `WITH contribution_periods AS (
           SELECT society.society_id,
                  society.contribution_due_day,
                  society.activated_at::date AS activated_on,
                  period.period_start::date AS period_start,
                  period.period_start::date
                    + least(
                        society.contribution_due_day,
                        extract(day FROM (
                          period.period_start::date
                          + interval '1 month'
                          - interval '1 day'
                        ))::int
                      ) - 1 AS due_date
             FROM funeral_spaces.society society
             CROSS JOIN LATERAL generate_series(
               date_trunc('month', society.activated_at)::date,
               date_trunc('month', current_date)::date,
               interval '1 month'
             ) AS period(period_start)
            WHERE society.status = 'active'
              AND society.activated_at IS NOT NULL
         ),
         applicable_fees AS (
           SELECT period.society_id,
                  period.period_start,
                  period.due_date,
                  member.member_id,
                  fee.monthly_contribution_amount
             FROM contribution_periods period
             JOIN funeral_spaces.society_member member
               ON member.society_id = period.society_id
              AND member.joined_at <= period.due_date
              AND (
                member.deactivated_at IS NULL
                OR member.deactivated_at::date >= period.due_date
              )
             JOIN LATERAL (
               SELECT schedule.monthly_contribution_amount
                 FROM funeral_spaces.society_fee_schedule schedule
                WHERE schedule.society_id = period.society_id
                  AND schedule.effective_from <= period.due_date
                  AND (
                    schedule.effective_to IS NULL
                    OR schedule.effective_to >= period.due_date
                  )
                ORDER BY schedule.effective_from DESC,
                         schedule.version_number DESC
                LIMIT 1
             ) fee ON true
            WHERE period.due_date >= period.activated_on
              AND period.due_date <= current_date
              AND fee.monthly_contribution_amount > 0
         )
         INSERT INTO funeral_spaces.society_contribution
             (society_id, member_id, period_start, due_date,
              amount_due, amount_paid, status)
         SELECT society_id, member_id, period_start, due_date,
                monthly_contribution_amount, 0,
                'unpaid'::funeral_spaces.society_contribution_status
           FROM applicable_fees
         ON CONFLICT (member_id, period_start) DO NOTHING`,
      );
      this.logger.log(
        `Contribution generation added ${result.rowCount ?? 0} monthly record(s).`,
      );
    } catch (error) {
      this.logger.error(
        'Monthly contribution generation failed.',
        error instanceof Error ? error.stack : String(error),
      );
    }
  }
}
