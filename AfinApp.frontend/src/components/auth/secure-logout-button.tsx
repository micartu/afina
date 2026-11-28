"use client";

import { signOut } from "next-auth/react";
import { useState } from "react";
import { LogoutIcon } from "@/components/dashboard/icons";

interface SecureLogoutButtonProps {
	/** Optional label. When omitted the button is icon-only. */
	label?: string;
	className?: string;
}

export function SecureLogoutButton({ label, className }: SecureLogoutButtonProps) {
	const [isLoggingOut, setIsLoggingOut] = useState(false);

	const handleLogout = async () => {
		try {
			setIsLoggingOut(true);

			// Server-side logout is more secure than the iframe approach
			const response = await fetch("/api/auth/secure-logout", {
				method: "POST",
				headers: {
					"Content-Type": "application/json",
				},
				credentials: "same-origin", // Important for security
			});

			if (!response.ok) {
				throw new Error("Logout failed");
			}

			// Clear client-side storage
			localStorage.clear();
			sessionStorage.clear();

			// Clear only auth-related cookies
			const authCookies = [
				"next-auth.session-token",
				"next-auth.csrf-token",
				"next-auth.callback-url",
			];
			authCookies.forEach((name) => {
				document.cookie = `${name}=; expires=Thu, 01 Jan 1970 00:00:00 UTC; path=/; secure; samesite=lax`;
			});

			// Redirect to home
			window.location.href = "/";
		} catch (error) {
			console.error("Logout error:", error);
			// Fallback to client-side signOut
			await signOut({ callbackUrl: "/" });
		}
	};

	return (
		<button
			type="button"
			onClick={handleLogout}
			disabled={isLoggingOut}
			aria-label={label ?? "Log out"}
			className={
				className ??
				"inline-flex items-center gap-1.5 rounded-full px-3 py-1.5 text-[14px] font-medium text-ios-red transition-colors hover:bg-ios-red/10 disabled:opacity-50"
			}
		>
			<LogoutIcon className="h-4 w-4" />
			{label ?? (isLoggingOut ? "Logging out…" : "Log out")}
		</button>
	);
}
