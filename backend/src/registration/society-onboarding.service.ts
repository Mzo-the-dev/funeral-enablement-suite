import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import type { PoolClient } from 'pg';

import { DatabaseService } from '../database/database.service';
import {
  ActivateSocietyOnboardingDto,
  SocietyOnboardingDto,
} from './dto/society-onboarding.dto';
import { RegistrationService } from './registration.service';

interface SocietyOfficeHolderInput {
  memberNumber: string;
  givenName: string;
  surname: string;
  joinedAt: string;
  roleCodes: string[];
}

@Injectable()
export class SocietyOnboardingService {
  constructor(
    private readonly database: DatabaseService,
    private readonly registrations: RegistrationService,
  ) {}

  async listOfficeRoles(
    sessionToken: string | undefined,
  ): Promise<{ role_code: string; display_name: string }[]> {
    await this.registrations.requirePlatformAdmin(sessionToken);
    const result = await this.database.query<{
      role_code: string;
      display_name: string;
    }>(
      `SELECT role_code, display_name
         FROM funeral_spaces.society_office_role
        ORDER BY CASE role_code
          WHEN 'chairperson' THEN 1
          WHEN 'vice_chairperson' THEN 2
          WHEN 'secretary' THEN 3
          WHEN 'treasurer' THEN 4
          WHEN 'claim_assessor' THEN 5
          WHEN 'claim_approver' THEN 6
          ELSE 7
        END, display_name`,
    );
    return result.rows;
  }

  async listOnboardingSocieties(
    sessionToken: string | undefined,
  ): Promise<Record<string, unknown>[]> {
    await this.registrations.requirePlatformAdmin(sessionToken);
    const result = await this.database.query(
      `SELECT society.society_id,
              society.society_code,
              society.display_name AS society_name,
              society.status::text AS society_status,
              space.space_id,
              space.display_name AS space_name,
              space.public_description,
              space.is_discoverable,
              schedule.monthly_contribution_amount::text
                AS monthly_contribution_amount,
              schedule.joining_fee_amount::text AS joining_fee_amount,
              schedule.effective_from::text AS fees_effective_from,
              registered.registration_number,
              registered.contact_person_name,
              registered.contact_email,
              registered.contact_phone,
              registered.physical_locality,
              registered.physical_province,
              registered.postal_address_same_as_physical,
              (account.society_id IS NOT NULL) AS has_receiving_account,
              society.created_at::text AS created_at,
              coalesce((
                SELECT jsonb_agg(jsonb_build_object(
                  'member_number', member.member_number,
                  'given_name', member.given_name,
                  'surname', member.surname,
                  'role_code', role.role_code,
                  'role_name', role.display_name
                ) ORDER BY role.role_code, member.member_number)
                FROM funeral_spaces.society_office_assignment assignment
                JOIN funeral_spaces.society_member member
                  ON member.member_id = assignment.member_id
                 AND member.society_id = assignment.society_id
                JOIN funeral_spaces.society_office_role role
                  ON role.role_code = assignment.role_code
                WHERE assignment.society_id = society.society_id
                  AND assignment.ended_at IS NULL
                  AND assignment.effective_from <= current_date
              ), '[]'::jsonb) AS office_assignments
         FROM funeral_spaces.society society
         JOIN funeral_spaces.space space
           ON space.society_id = society.society_id
          AND space.space_type_id = (
            SELECT space_type_id
              FROM funeral_spaces.space_type
             WHERE code = 'society'
          )
         JOIN funeral_spaces.society_fee_schedule schedule
           ON schedule.society_id = society.society_id
          AND schedule.effective_to IS NULL
         LEFT JOIN funeral_spaces.society_registered_details registered
           ON registered.society_id = society.society_id
         LEFT JOIN funeral_spaces.society_payment_account account
           ON account.society_id = society.society_id
        WHERE society.status = 'onboarding'
        ORDER BY society.created_at, society.society_code`,
    );
    return result.rows;
  }

  async createSociety(
    sessionToken: string | undefined,
    input: SocietyOnboardingDto,
  ): Promise<Record<string, unknown>> {
    const officeHolders = normalizeOfficeHolders(input.officeHolders);
    const assignedRoles = new Set(officeHolders.flatMap((holder) => holder.roleCodes));
    if (!assignedRoles.has('chairperson') || !assignedRoles.has('treasurer')) {
      throw new BadRequestException(
        'Assign both a Chairperson and a Treasurer before creating the Society.',
      );
    }

    try {
      return await this.database.transaction(async (client) => {
        const admin = await this.registrations.requirePlatformAdmin(
          sessionToken,
          client,
        );
        await this.validateRoleCodes(client, officeHolders);

        const societyCode = input.societyCode.trim().toUpperCase();
        const societyName = requiredText(input.societyName, 'Society name', 160);
        const spaceName = requiredText(input.spaceName, 'Space name', 160);
        const reason = requiredText(input.reason, 'Audit reason', 500, 10);
        const branchCode = trimOrNull(input.receivingAccount.branchCode);
        if (branchCode && !/^[A-Za-z0-9 -]{3,12}$/.test(branchCode)) {
          throw new BadRequestException('Enter a valid branch code.');
        }
        if (!/^[A-Z0-9-]{3,80}$/.test(societyCode)) {
          throw new BadRequestException(
            'Society code must contain 3–80 letters, numbers, or hyphens.',
          );
        }
        const spaceType = await client.query<{ space_type_id: number }>(
          `SELECT space_type_id
             FROM funeral_spaces.space_type
            WHERE code = 'society' AND is_enabled`,
        );
        if (!spaceType.rows[0]) {
          throw new ConflictException('Society Spaces are not enabled.');
        }

        const societyResult = await client.query<{ society_id: string }>(
          `INSERT INTO funeral_spaces.society
              (society_code, display_name, status)
           VALUES ($1, $2, 'onboarding')
           RETURNING society_id`,
          [societyCode, societyName],
        );
        const societyId = societyResult.rows[0].society_id;
        const spaceResult = await client.query<{ space_id: string }>(
          `INSERT INTO funeral_spaces.space
              (society_id, space_type_id, display_name, status,
               is_discoverable, public_description)
           VALUES ($1, $2, $3, 'onboarding', $4, $5)
           RETURNING space_id`,
          [
            societyId,
            spaceType.rows[0].space_type_id,
            spaceName,
            input.isDiscoverable,
            trimOrNull(input.publicDescription),
          ],
        );
        const spaceId = spaceResult.rows[0].space_id;
        const batchId = randomUUID();
        const idempotencyKey = `operator-onboarding-${randomUUID()}`;
        const officeAssignmentCount = officeHolders.reduce(
          (count, holder) => count + holder.roleCodes.length,
          0,
        );

        await client.query(
          `INSERT INTO funeral_spaces.society_onboarding_batch
              (onboarding_batch_id, society_id, idempotency_key, source_type,
               status, received_member_count, active_member_count,
               office_assignment_count, created_by_user_id, committed_at)
           VALUES ($1, $2, $3, 'admin_assisted', 'committed',
                   $4, $4, $5, $6, now())`,
          [
            batchId,
            societyId,
            idempotencyKey,
            officeHolders.length,
            officeAssignmentCount,
            admin.user_id,
          ],
        );

        const registered = input.registeredDetails;
        const physical = registered.physicalAddress;
        const postal = registered.postalAddress;
        await client.query(
          `INSERT INTO funeral_spaces.society_registered_details (
             society_id, registration_number, contact_person_name,
             contact_email, contact_phone,
             physical_address_line_1, physical_address_line_2,
             physical_locality, physical_province, physical_postal_code,
             physical_country_code, postal_address_same_as_physical,
             postal_address_line_1, postal_address_line_2, postal_locality,
             postal_province, postal_postal_code, postal_country_code
           ) VALUES (
             $1, $2, $3, $4, $5, $6, $7, $8, $9, $10,
             $11, $12, $13, $14, $15, $16, $17, $18
           )`,
          [
            societyId,
            trimOrNull(registered.registrationNumber),
            trimOrNull(registered.contactPersonName),
            trimOrNull(registered.contactEmail)?.toLowerCase() ?? null,
            trimOrNull(registered.contactPhone),
            trimOrNull(physical.line1),
            trimOrNull(physical.line2),
            trimOrNull(physical.locality),
            trimOrNull(physical.province),
            trimOrNull(physical.postalCode),
            (physical.countryCode?.trim().toUpperCase() || 'ZA'),
            registered.postalAddressSameAsPhysical,
            registered.postalAddressSameAsPhysical
              ? null
              : trimOrNull(postal.line1),
            registered.postalAddressSameAsPhysical
              ? null
              : trimOrNull(postal.line2),
            registered.postalAddressSameAsPhysical
              ? null
              : trimOrNull(postal.locality),
            registered.postalAddressSameAsPhysical
              ? null
              : trimOrNull(postal.province),
            registered.postalAddressSameAsPhysical
              ? null
              : trimOrNull(postal.postalCode),
            (postal.countryCode?.trim().toUpperCase() || 'ZA'),
          ],
        );

        const fees = await client.query<{ fee_schedule_id: string }>(
          `INSERT INTO funeral_spaces.society_fee_schedule
              (society_id, onboarding_batch_id, version_number,
               monthly_contribution_amount, joining_fee_amount, currency_code,
               effective_from, approved_by_user_id, approved_at)
           VALUES ($1, $2, 1, $3, $4, 'ZAR', $5::date, $6, now())
           RETURNING fee_schedule_id`,
          [
            societyId,
            batchId,
            input.monthlyContributionAmount,
            input.joiningFeeAmount,
            input.feesEffectiveFrom,
            admin.user_id,
          ],
        );

        const account = input.receivingAccount;
        await client.query(
          `INSERT INTO funeral_spaces.society_payment_account
              (society_id, bank_name, account_name, account_number, branch_code,
               updated_by_user_id)
           VALUES ($1, $2, $3, $4, $5, $6)`,
          [
            societyId,
            requiredText(account.bankName, 'Bank name', 120),
            requiredText(account.accountName, 'Account name', 160),
            requiredText(account.accountNumber, 'Account number', 34, 4),
            branchCode,
            admin.user_id,
          ],
        );
        await client.query(
          `INSERT INTO funeral_spaces.society_payment_account_audit
              (society_id, changed_by_user_id, changed_fields)
           VALUES ($1, $2, $3)`,
          [
            societyId,
            admin.user_id,
            ['bank_name', 'account_name', 'account_number', 'branch_code'],
          ],
        );

        const createdMembers: Array<{
          memberId: string;
          memberNumber: string;
          roleCodes: string[];
        }> = [];
        for (const holder of officeHolders) {
          const member = await client.query<{ member_id: string }>(
            `INSERT INTO funeral_spaces.society_member
                (society_id, onboarding_batch_id, member_number,
                 given_name, surname, joined_at)
             VALUES ($1, $2, $3, $4, $5, $6::date)
             RETURNING member_id`,
            [
              societyId,
              batchId,
              holder.memberNumber,
              holder.givenName,
              holder.surname,
              holder.joinedAt,
            ],
          );
          createdMembers.push({
            memberId: member.rows[0].member_id,
            memberNumber: holder.memberNumber,
            roleCodes: holder.roleCodes,
          });
        }

        for (const member of createdMembers) {
          for (const roleCode of member.roleCodes) {
            await client.query(
              `INSERT INTO funeral_spaces.society_office_assignment
                  (society_id, member_id, role_code, onboarding_batch_id,
                   effective_from)
               VALUES ($1, $2, $3, $4, current_date)`,
              [societyId, member.memberId, roleCode, batchId],
            );
          }
        }

        await client.query(
          `INSERT INTO funeral_spaces.society_onboarding_audit
              (society_id, actor_user_id, action, reason, after_data)
           VALUES ($1, $2, 'society_created', $3, $4::jsonb)`,
          [
            societyId,
            admin.user_id,
            reason,
            JSON.stringify({
              society_code: societyCode,
              space_id: spaceId,
              fee_schedule_id: fees.rows[0].fee_schedule_id,
              office_holder_count: createdMembers.length,
              office_assignment_count: officeAssignmentCount,
            }),
          ],
        );

        return {
          society_id: societyId,
          society_code: societyCode,
          society_name: societyName,
          space_id: spaceId,
          space_name: spaceName,
          status: 'onboarding',
          office_holder_count: createdMembers.length,
          message:
            'Society setup saved. It will remain unavailable until the operator activates it.',
        };
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'The Society code or an initial member number is already in use.',
        );
      }
      throw error;
    }
  }

  async activateSociety(
    sessionToken: string | undefined,
    societyId: string,
    input: ActivateSocietyOnboardingDto,
  ): Promise<Record<string, unknown>> {
    const reason = requiredText(input.reason, 'Audit reason', 500, 10);
    return this.database.transaction(async (client) => {
      const admin = await this.registrations.requirePlatformAdmin(
        sessionToken,
        client,
      );
      const society = await client.query<{
        society_id: string;
        society_code: string;
        display_name: string;
        status: string;
      }>(
        `SELECT society_id, society_code, display_name, status::text
           FROM funeral_spaces.society
          WHERE society_id = $1
          FOR UPDATE`,
        [societyId],
      );
      const current = society.rows[0];
      if (!current) throw new NotFoundException('Society was not found.');
      if (current.status !== 'onboarding') {
        throw new ConflictException(
          'Only a Society in onboarding can be activated.',
        );
      }

      const space = await client.query<{ space_id: string; status: string }>(
        `SELECT space.space_id, space.status::text
           FROM funeral_spaces.space space
           JOIN funeral_spaces.space_type type
             ON type.space_type_id = space.space_type_id
          WHERE space.society_id = $1 AND type.code = 'society'
          FOR UPDATE OF space`,
        [societyId],
      );
      const currentSpace = space.rows[0];
      if (!currentSpace || currentSpace.status !== 'onboarding') {
        throw new ConflictException(
          'The Society Space is missing or is not in onboarding.',
        );
      }

      const roles = await client.query<{ role_code: string }>(
        `SELECT DISTINCT role_code
           FROM funeral_spaces.society_office_assignment
          WHERE society_id = $1
            AND ended_at IS NULL
            AND effective_from <= current_date`,
        [societyId],
      );
      const assignedRoles = new Set(roles.rows.map((row) => row.role_code));
      if (!assignedRoles.has('chairperson') || !assignedRoles.has('treasurer')) {
        throw new ConflictException(
          'Assign both a Chairperson and a Treasurer before activation.',
        );
      }

      const account = await client.query(
        `SELECT 1 FROM funeral_spaces.society_payment_account WHERE society_id = $1`,
        [societyId],
      );
      const feeSchedule = await client.query(
        `SELECT 1 FROM funeral_spaces.society_fee_schedule
          WHERE society_id = $1
            AND effective_to IS NULL
            AND effective_from <= current_date`,
        [societyId],
      );
      if (!account.rowCount || !feeSchedule.rowCount) {
        throw new ConflictException(
          'Receiving bank details and a current fee schedule are required before activation.',
        );
      }

      await client.query(
        `UPDATE funeral_spaces.society
            SET status = 'active', updated_at = now()
          WHERE society_id = $1`,
        [societyId],
      );
      await client.query(
        `UPDATE funeral_spaces.space
            SET status = 'active', updated_at = now()
          WHERE space_id = $1`,
        [currentSpace.space_id],
      );
      await client.query(
        `INSERT INTO funeral_spaces.society_onboarding_audit
            (society_id, actor_user_id, action, reason, before_data, after_data)
         VALUES ($1, $2, 'society_activated', $3, $4::jsonb, $5::jsonb)`,
        [
          societyId,
          admin.user_id,
          reason,
          JSON.stringify({ society_status: current.status, space_status: currentSpace.status }),
          JSON.stringify({ society_status: 'active', space_status: 'active' }),
        ],
      );

      return {
        society_id: societyId,
        society_code: current.society_code,
        society_name: current.display_name,
        space_id: currentSpace.space_id,
        status: 'active',
      };
    });
  }

  private async validateRoleCodes(
    client: PoolClient,
    officeHolders: SocietyOfficeHolderInput[],
  ): Promise<void> {
    const requested = [...new Set(officeHolders.flatMap((holder) => holder.roleCodes))];
    const result = await client.query<{ role_code: string }>(
      `SELECT role_code
         FROM funeral_spaces.society_office_role
        WHERE role_code = ANY($1::text[])`,
      [requested],
    );
    const knownRoles = new Set(result.rows.map((row) => row.role_code));
    const unknown = requested.filter((role) => !knownRoles.has(role));
    if (unknown.length > 0) {
      throw new BadRequestException(
        `Unknown Society office role: ${unknown.join(', ')}.`,
      );
    }

    const assignedBy = new Map<string, string>();
    for (const holder of officeHolders) {
      for (const roleCode of holder.roleCodes) {
        const existingMemberNumber = assignedBy.get(roleCode);
        if (existingMemberNumber) {
          throw new BadRequestException(
            `The ${roleCode} role is assigned more than once.`,
          );
        }
        assignedBy.set(roleCode, holder.memberNumber);
      }
    }
  }
}

function normalizeOfficeHolders(
  input: SocietyOnboardingDto['officeHolders'],
): SocietyOfficeHolderInput[] {
  if (input.length === 0) {
    throw new BadRequestException('Enter at least one initial office holder.');
  }
  const memberNumbers = new Set<string>();
  return input.map((holder) => {
    const memberNumber = holder.memberNumber.trim().toUpperCase();
    const givenName = holder.givenName.trim();
    const surname = holder.surname.trim();
    const roleCodes = holder.roleCodes.map((role) => role.trim().toLowerCase());
    if (!memberNumber || !givenName || !surname) {
      throw new BadRequestException(
        'Each initial office holder needs a member number, first name, and surname.',
      );
    }
    if (memberNumbers.has(memberNumber)) {
      throw new BadRequestException(
        `Member number ${memberNumber} is listed more than once.`,
      );
    }
    memberNumbers.add(memberNumber);
    if (new Set(roleCodes).size !== roleCodes.length) {
      throw new BadRequestException(
        `Member ${memberNumber} has a duplicate office role.`,
      );
    }
    if (roleCodes.some((roleCode) => roleCode.length === 0)) {
      throw new BadRequestException(
        `Member ${memberNumber} has an empty office role.`,
      );
    }
    if (holder.joinedAt > new Date().toISOString().slice(0, 10)) {
      throw new BadRequestException(
        `Member ${memberNumber} cannot have a future start date.`,
      );
    }
    return {
      memberNumber,
      givenName,
      surname,
      joinedAt: holder.joinedAt,
      roleCodes,
    };
  });
}

function trimOrNull(value: string | undefined): string | null {
  return value?.trim() || null;
}

function requiredText(
  value: string,
  fieldName: string,
  maxLength: number,
  minLength = 1,
): string {
  const text = value.trim();
  if (text.length < minLength || text.length > maxLength) {
    throw new BadRequestException(
      `${fieldName} must be between ${minLength} and ${maxLength} characters.`,
    );
  }
  return text;
}

function isUniqueViolation(error: unknown): boolean {
  return (
    error !== null &&
    typeof error === 'object' &&
    'code' in error &&
    (error as { code?: string }).code === '23505'
  );
}
