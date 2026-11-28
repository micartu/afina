import { auth } from "@/auth";
import { redirect } from "next/navigation";
import { ImportCsvView } from "@/components/transactions/ImportCsvView";

export default async function ImportPage() {
	const session = await auth();

	if (!session) {
		redirect("/login?callbackUrl=/dashboard/import");
	}

	return (
		<div className="space-y-4">
			<p className="px-1 text-[13px] text-ios-gray">
				Upload a bank CSV export. Accounts, categories and transfer pairs are created
				automatically and duplicates are skipped.
			</p>
			<ImportCsvView initialAccessToken={session.accessToken} />
		</div>
	);
}