import { AccountDetailScreen } from "@/components/accounts/account-detail-screen";

export default async function AccountDetailPage({
	params,
}: {
	params: Promise<{ id: string }>;
}) {
	const { id } = await params;
	return <AccountDetailScreen accountId={id} />;
}
