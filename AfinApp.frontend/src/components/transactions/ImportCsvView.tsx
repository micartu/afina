"use client";

import { useRef, useState } from "react";
import { useSession } from "next-auth/react";
import { useFinanceData } from "@/components/dashboard/finance-data";
import { ImportIcon } from "@/components/dashboard/icons";
import { transactionsApi } from "@/lib/api/finance";
import type { ImportResult } from "@/lib/api/types";

interface ImportCsvViewProps {
	/** Access token from the server session used for first paint. */
	initialAccessToken?: string | null;
}

type Status = "idle" | "reading" | "importing" | "done" | "error";

const CARD = "rounded-2xl bg-white shadow-[0_1px_2px_rgba(0,0,0,0.04)]";

export function ImportCsvView({ initialAccessToken }: ImportCsvViewProps) {
	const { data: session, status: sessionStatus } = useSession();
	const accessToken = session?.accessToken ?? initialAccessToken ?? null;
	const { reload } = useFinanceData();

	const fileInputRef = useRef<HTMLInputElement>(null);
	const [fileName, setFileName] = useState<string | null>(null);
	const [csv, setCsv] = useState<string | null>(null);
	const [status, setStatus] = useState<Status>("idle");
	const [error, setError] = useState<string | null>(null);
	const [result, setResult] = useState<ImportResult | null>(null);

	const busy = status === "reading" || status === "importing";

	const onFileChange = async (file: File | undefined) => {
		setResult(null);
		setError(null);
		setCsv(null);
		setFileName(null);

		if (!file) {
			setStatus("idle");
			return;
		}

		try {
			setStatus("reading");
			const text = await file.text();

			if (!text.trim()) {
				throw new Error("The selected file is empty.");
			}

			setCsv(text);
			setFileName(file.name);
			setStatus("idle");
		} catch (e) {
			setStatus("error");
			setError(e instanceof Error ? e.message : "Could not read the file.");
		}
	};

	const onSubmit = async () => {
		if (!csv) return;

		try {
			setStatus("importing");
			setError(null);
			setResult(null);

			const res = await transactionsApi.importCsv(csv, accessToken);

			setResult(res);
			setStatus("done");
			// Refresh the shared cache so the other tabs show the new rows.
			reload();

			// Reset the picker so the same file can be imported again if needed.
			setCsv(null);
			setFileName(null);
			if (fileInputRef.current) fileInputRef.current.value = "";
		} catch (e) {
			setStatus("error");
			setError(e instanceof Error ? e.message : "Import failed.");
		}
	};

	const reset = () => {
		setCsv(null);
		setFileName(null);
		setResult(null);
		setError(null);
		setStatus("idle");
		if (fileInputRef.current) fileInputRef.current.value = "";
	};

	return (
		<div className="space-y-6">
			<section className={CARD}>
				<div className="flex items-center gap-3 px-4 py-3">
					<span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-ios-blue/12 text-ios-blue">
						<ImportIcon className="h-[18px] w-[18px]" />
					</span>
					<div className="min-w-0">
						<p className="text-[15px] font-medium text-[#1c1c1e]">CSV file</p>
						<p className="text-[13px] text-ios-gray">
							{fileName ? `${fileName} · ${csv?.split("\n").length ?? 0} lines` : "Nothing selected"}
						</p>
					</div>
				</div>

				<div className="border-t border-black/[0.06] px-4 py-3">
					<label htmlFor="csv-file" className="sr-only">
						CSV file
					</label>
					<input
						ref={fileInputRef}
						id="csv-file"
						data-testid="csv-file-input"
						type="file"
						accept=".csv,text/csv,text/plain"
						disabled={busy}
						onChange={(e) => void onFileChange(e.target.files?.[0])}
						className="block w-full cursor-pointer text-[13px] text-ios-label2 file:mr-3 file:cursor-pointer file:rounded-lg file:border-0 file:bg-ios-blue/12 file:px-3 file:py-1.5 file:text-[13px] file:font-semibold file:text-ios-blue disabled:cursor-not-allowed disabled:opacity-60"
					/>
					<p className="mt-2 text-[12px] leading-relaxed text-ios-gray">
						Expected header:{" "}
						<code className="rounded bg-black/[0.05] px-1 py-0.5 text-[11px]">
							date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes
						</code>
					</p>
				</div>

				<div className="flex flex-wrap items-center gap-3 border-t border-black/[0.06] px-4 py-3">
					<button
						type="button"
						data-testid="import-submit"
						onClick={() => void onSubmit()}
						disabled={!csv || busy || sessionStatus === "loading"}
						className="rounded-xl bg-ios-blue px-4 py-2 text-[15px] font-semibold text-white transition-opacity hover:opacity-90 disabled:cursor-not-allowed disabled:bg-ios-gray/40"
					>
						{status === "importing" ? "Importing…" : "Import transactions"}
					</button>

					{(csv || result || error) && (
						<button
							type="button"
							onClick={reset}
							disabled={busy}
							className="rounded-xl bg-black/[0.06] px-4 py-2 text-[15px] font-medium text-[#1c1c1e] transition-colors hover:bg-black/[0.1] disabled:opacity-60"
						>
							Reset
						</button>
					)}
				</div>

				{sessionStatus !== "loading" && !accessToken && (
					<p role="alert" className="px-4 pb-3 text-[13px] text-ios-red">
						No access token in your session. Please sign in again.
					</p>
				)}
			</section>

			{status === "error" && error && (
				<div
					data-testid="import-error"
					role="alert"
					className="rounded-2xl border border-ios-red/25 bg-ios-red/10 p-4 text-[13px] text-ios-red"
				>
					<strong className="font-semibold">Import failed.</strong> {error}
				</div>
			)}

			{result && (
				<section data-testid="import-result" className={CARD}>
					<h3 className="border-b border-black/[0.06] px-4 py-2.5 text-[13px] font-semibold uppercase tracking-wide text-ios-gray">
						Import finished
					</h3>

					<dl className="grid grid-cols-3 divide-x divide-black/[0.06]">
						<Summary label="Imported" value={result.imported} tone="positive" />
						<Summary label="Skipped (duplicates)" value={result.skipped} />
						<Summary label="Transfers paired" value={result.transfers} />
					</dl>

					{result.errors?.length > 0 && (
						<div className="border-t border-black/[0.06] p-4">
							<h4 className="text-[13px] font-semibold text-[#1c1c1e]">
								{result.errors.length} row
								{result.errors.length === 1 ? "" : "s"} could not be imported
							</h4>
							<ul
								data-testid="import-errors-list"
								className="mt-2 max-h-64 space-y-1 overflow-auto rounded-xl bg-ios-orange/10 p-3 text-[13px] text-[#8a5a00]"
							>
								{result.errors.map((msg, i) => (
									<li key={i}>{msg}</li>
								))}
							</ul>
						</div>
					)}
				</section>
			)}
		</div>
	);
}

function Summary({
	label,
	value,
	tone = "neutral",
}: {
	label: string;
	value: number;
	tone?: "neutral" | "positive";
}) {
	const toneClass = tone === "positive" ? "text-ios-green" : "text-[#1c1c1e]";

	return (
		<div className="px-3 py-3">
			<dt className="text-[11px] font-medium leading-tight text-ios-gray">{label}</dt>
			<dd
				data-testid={`import-summary-${label.toLowerCase().replace(/[^a-z]+/g, "-")}`}
				className={`mt-1 text-[20px] font-semibold tabular-nums ${toneClass}`}
			>
				{value}
			</dd>
		</div>
	);
}