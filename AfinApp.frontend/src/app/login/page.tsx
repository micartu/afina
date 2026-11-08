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
    <div className="flex min-h-screen items-center justify-center bg-gradient-to-br from-slate-50 via-white to-blue-50 px-4">
      <div className="w-full max-w-sm space-y-8 rounded-xl border border-gray-200 bg-white p-8 shadow-lg">
        <div className="text-center">
          <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-xl bg-blue-600 text-xl font-bold text-white">
            A
          </div>
          <h1 className="mt-4 text-2xl font-bold text-gray-900">Sign in to Afina</h1>
          <p className="mt-2 text-sm text-gray-600">
            Access your family&apos;s accounts and transactions.
          </p>
        </div>

        {params.error && (
          <p
            role="alert"
            data-testid="login-error"
            className="rounded-md border border-rose-200 bg-rose-50 px-3 py-2 text-sm text-rose-700"
          >
            Sign-in failed. Please try again.
          </p>
        )}

        <div className="flex flex-col items-center gap-3">
          <LoginButton callbackUrl={params.callbackUrl} />
          <p className="text-xs text-gray-500">Authentication is handled by Keycloak.</p>
        </div>
      </div>
    </div>
  );
}
