import { redirect } from "next/navigation";
import { auth } from "@/auth";
import { DashboardShell } from "@/components/dashboard/dashboard-shell";

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
	const session = await auth();

	if (!session) {
		redirect("/login?callbackUrl=/dashboard");
	}

	return (
		<DashboardShell initialAccessToken={session.accessToken}>{children}</DashboardShell>
	);
}
