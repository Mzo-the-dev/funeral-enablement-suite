export type PaystackEnvironment = 'test' | 'live';

export function getPaystackEnvironment(): PaystackEnvironment | null {
  const secretKey = process.env.PAYSTACK_SECRET_KEY?.trim();
  if (secretKey?.startsWith('sk_test_')) return 'test';
  if (secretKey?.startsWith('sk_live_')) return 'live';
  return null;
}

export function getPaystackContributionCallbackUrl(): string | null {
  const callbackUrl = process.env.PAYSTACK_CALLBACK_URL?.trim();
  if (!callbackUrl) return null;

  try {
    const url = new URL(callbackUrl);
    if (url.protocol !== 'https:') return null;
    const callbackPath = '/api/webhooks/paystack/callback';
    if (!url.pathname.endsWith(callbackPath)) return null;
    url.pathname = `${url.pathname.slice(0, -'callback'.length)}contribution-callback`;
    return url.toString();
  } catch {
    return null;
  }
}

export function isPaystackContributionReady(
  subaccountCode: string | null | undefined,
): boolean {
  return Boolean(
    subaccountCode &&
      getPaystackEnvironment() &&
      getPaystackContributionCallbackUrl(),
  );
}
