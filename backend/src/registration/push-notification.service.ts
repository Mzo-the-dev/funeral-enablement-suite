import { Injectable, Logger } from '@nestjs/common';
import { applicationDefault, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';

export type PushDeliveryStatus = 'sent' | 'failed' | 'not_configured' | 'no_devices';

@Injectable()
export class PushNotificationService {
  private readonly logger = new Logger(PushNotificationService.name);

  async notifyMembershipApprovers(
    installationIds: string[],
    spaceId: string,
  ): Promise<PushDeliveryStatus> {
    if (installationIds.length === 0) return 'no_devices';

    const projectId = process.env.FIREBASE_PROJECT_ID?.trim();
    if (!projectId) return 'not_configured';

    try {
      const appName = `funeral-spaces-${projectId}`;
      const app =
        getApps().find((candidate) => candidate.name === appName) ??
        initializeApp(
          { credential: applicationDefault(), projectId },
          appName,
        );
      const result = await getMessaging(app).sendEachForMulticast({
        // firebase-admin 13.x accepts Firebase installation IDs in `tokens`.
        tokens: installationIds,
        notification: {
          title: 'Membership application',
          body: 'A new application is waiting for your review.',
        },
        data: { type: 'membership_request', spaceId },
      });

      if (result.failureCount > 0) {
        this.logger.warn(
          `Membership push delivery had ${result.failureCount} failed device(s) for Space ${spaceId}.`,
        );
      }
      return result.successCount > 0 ? 'sent' : 'failed';
    } catch (error) {
      this.logger.error(
        `Could not send membership push notification for Space ${spaceId}.`,
        error instanceof Error ? error.stack : String(error),
      );
      return 'failed';
    }
  }
}
