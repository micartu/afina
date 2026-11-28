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
      className="w-full rounded-xl bg-ios-blue px-4 py-3 text-[15px] font-semibold text-white transition-opacity hover:opacity-90 focus:outline-none focus-visible:ring-2 focus-visible:ring-ios-blue/40 active:opacity-80"
    >
      Login with Keycloak
    </button>
  );
}
