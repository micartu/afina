import { LoginButton } from "@/components/auth/login-button";
import { redirect } from "next/navigation";
import { auth } from "@/auth";
import { authConfig } from "@/config/auth.config";

export default async function LoginPage({
  searchParams,
}: {
  searchParams: Promise<{ callbackUrl?: string; error?: string }>;
}) {
  const session = await auth();
  const params = await searchParams;

  if (session) {
    redirect(params.callbackUrl || "/dashboard");
  }

  // If autoRedirectToKeycloak is enabled, perform server-side redirect
  if (authConfig.autoRedirectToKeycloak) {
    const callbackUrl = params.callbackUrl || "/dashboard";
    // Redirect to the NextAuth signin endpoint
    redirect(`/api/auth/signin?callbackUrl=${encodeURIComponent(callbackUrl)}`);
  }

  return (
    <div className="flex min-h-screen items-center justify-center bg-ios-grouped px-4">
      <div className="w-full max-w-sm space-y-7 rounded-2xl bg-white p-7 shadow-[0_1px_2px_rgba(0,0,0,0.04),0_8px_24px_rgba(0,0,0,0.06)]">
        <div className="text-center">
          <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-[13px] bg-ios-blue text-xl font-bold text-white">
            A
          </div>
          <h1 className="mt-4 text-[22px] font-bold tracking-tight text-[#1c1c1e]">
            Sign in to Afina
          </h1>
          <p className="mt-1.5 text-[13px] text-ios-gray">
            Access your family&apos;s accounts and transactions.
          </p>
        </div>

        {params.error && (
          <p
            role="alert"
            data-testid="login-error"
            className="rounded-xl border border-ios-red/25 bg-ios-red/10 px-3 py-2 text-[13px] text-ios-red"
          >
            Sign-in failed. Please try again.
          </p>
        )}

        <div className="flex flex-col items-center gap-3">
          <LoginButton callbackUrl={params.callbackUrl} />
          <p className="text-[12px] text-ios-gray">Authentication is handled by Keycloak.</p>
        </div>
      </div>
    </div>
  );
}
