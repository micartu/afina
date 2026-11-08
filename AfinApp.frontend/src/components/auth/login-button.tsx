"use client";

import { signIn } from "next-auth/react";

export function LoginButton({ callbackUrl = "/dashboard" }: { callbackUrl?: string }) {
  const handleLogin = () => {
    signIn("keycloak", { callbackUrl });
  };

  return (
    <button
      type="button"
      data-testid="login-button"
      onClick={handleLogin}
      className="w-full rounded-md bg-blue-600 px-4 py-2.5 font-medium text-white transition-colors hover:bg-blue-700 focus:outline-none focus:ring-2 focus:ring-blue-300"
    >
      Login with Keycloak
    </button>
  );
}
