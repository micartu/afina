"use client";

import { useRef, useState } from "react";
import Link from "next/link";
import { useSession } from "next-auth/react";
import { transactionsApi } from "@/lib/api/finance";
import type { ImportResult } from "@/lib/api/types";

interface ImportCsvViewProps {
    /** Access token from the server session used for first paint. */
    initialAccessToken?: string | null;
}

type Status = "idle" | "reading" | "importing" | "done" | "error";

export function ImportCsvView({ initialAccessToken }: ImportCsvViewProps) {
    const { data: session, status: sessionStatus } = useSession();
    const accessToken = session?.accessToken ?? initialAccessToken ?? null;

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
            <section className="space-y-4 rounded-lg border border-gray-200 bg-white p-6 shadow-sm">
                <div>
                    <label
                        htmlFor="csv-file"
                        className="block text-sm font-medium text-gray-900"
                    >
                        CSV file
                    </label>
                    <p className="mt-1 text-xs text-gray-500">
                        Expected header:{" "}
                        <code className="rounded bg-gray-100 px-1 py-0.5 text-[11px]">
                            date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes
                        </code>
                    </p>

                    <input
                        ref={fileInputRef}
                        id="csv-file"
                        data-testid="csv-file-input"
                        type="file"
                        accept=".csv,text/csv,text/plain"
                        disabled={busy}
                        onChange={(e) => void onFileChange(e.target.files?.[0])}
                        className="mt-3 block w-full cursor-pointer rounded-md border border-gray-300 bg-white px-3 py-2 text-sm text-gray-700 file:mr-3 file:rounded-md file:border-0 file:bg-blue-600 file:px-3 file:py-1.5 file:text-sm file:font-medium file:text-white hover:file:bg-blue-700 disabled:cursor-not-allowed disabled:opacity-60"
                    />
                </div>

                {fileName && (
                    <p data-testid="csv-file-name" className="text-sm text-gray-600">
                        Selected <span className="font-medium text-gray-900">{fileName}</span> (
                        {csv?.split("\n").length ?? 0} lines)
                    </p>
                )}

                <div className="flex flex-wrap items-center gap-3">
                    <button
                        type="button"
                        data-testid="import-submit"
                        onClick={() => void onSubmit()}
                        disabled={!csv || busy || sessionStatus === "loading"}
                        className="rounded-md bg-blue-600 px-4 py-2 text-sm font-medium text-white transition-colors hover:bg-blue-700 disabled:cursor-not-allowed disabled:bg-gray-300"
                    >
                        {status === "importing" ? "Importing…" : "Import transactions"}
                    </button>

                    {(csv || result || error) && (
                        <button
                            type="button"
                            onClick={reset}
                            disabled={busy}
                            className="rounded-md border border-gray-300 bg-white px-4 py-2 text-sm font-medium text-gray-700 transition-colors hover:bg-gray-50 disabled:opacity-60"
                        >
                            Reset
                        </button>
                    )}

                    <Link
                        href="/dashboard"
                        className="text-sm font-medium text-blue-600 hover:text-blue-700"
                    >
                        View transactions
                    </Link>
                </div>

                {sessionStatus !== "loading" && !accessToken && (
                    <p role="alert" className="text-sm text-rose-700">
                        No access token in your session. Please sign in again.
                    </p>
                )}
            </section>

            {status === "error" && error && (
                <div
                    data-testid="import-error"
                    role="alert"
                    className="rounded-lg border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700"
                >
                    <strong className="font-semibold">Import failed.</strong> {error}
                </div>
            )}

            {result && (
                <section
                    data-testid="import-result"
                    className="space-y-4 rounded-lg border border-gray-200 bg-white p-6 shadow-sm"
                >
                    <h3 className="text-lg font-semibold text-gray-900">Import finished</h3>

                    <dl className="grid gap-4 sm:grid-cols-3">
                        <Summary label="Imported" value={result.imported} tone="positive" />
                        <Summary label="Skipped (duplicates)" value={result.skipped} />
                        <Summary label="Transfers paired" value={result.transfers} />
                    </dl>

                    {result.errors?.length > 0 && (
                        <div>
                            <h4 className="text-sm font-semibold text-gray-900">
                                {result.errors.length} row
                                {result.errors.length === 1 ? "" : "s"} could not be imported
                            </h4>
                            <ul
                                data-testid="import-errors-list"
                                className="mt-2 max-h-64 space-y-1 overflow-auto rounded-md border border-amber-200 bg-amber-50 p-3 text-sm text-amber-900"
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
    const toneClass = tone === "positive" ? "text-emerald-600" : "text-gray-900";

    return (
        <div>
            <dt className="text-xs font-semibold uppercase tracking-wide text-gray-500">{label}</dt>
            <dd
                data-testid={`import-summary-${label.toLowerCase().replace(/[^a-z]+/g, "-")}`}
                className={`mt-1 text-2xl font-bold tabular-nums ${toneClass}`}
            >
                {value}
            </dd>
        </div>
    );
}
