using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// One parsed row of the bank CSV export.
/// </summary>
/// <param name="ActorName">
/// Who made the movement: the cleaned-up value of the <c>payee</c> column, or <c>null</c>
/// when the row names nobody (<see cref="TransactionCsvParser.ResolveActorName"/>).
/// </param>
/// <param name="TransferMarker">
/// <see cref="TransactionCsvParser.TransferIn"/> / <see cref="TransactionCsvParser.TransferOut"/> when the
/// row is one leg of an inter-account transfer, otherwise <c>null</c>. The original marker is kept
/// in <see cref="Project"/> for display purposes, so the classification lives in this field.
/// The marker — not the row's position in the file — says which leg this is.
/// </param>
public sealed record CsvTransactionRow(
        int LineNumber,
        DateTime Date,
        string AccountName,
        decimal Amount,
        string Currency,
        string? CategoryName,
        string? Payee,
        string? Notes,
        string? Project,
        string? Location,
        string? Parent,
        string? ActorName = null,
        string? TransferMarker = null
        );

/// <summary>
/// A parsed CSV document: all data rows plus the parse errors encountered while reading it.
/// </summary>
public sealed record ParsedCsvDocument(
        IReadOnlyList<CsvTransactionRow> Rows,
        IReadOnlyList<string> Errors
        );

/// <summary>
/// Parses the transaction CSV export.
///
/// Expected header (order independent, case/space insensitive):
/// <c>date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes</c>
///
/// The CSV uses <c>Transfer In</c> / <c>Transfer Out</c> entries when money moves between accounts.
/// The importer keeps *both* legs as separate transactions (a transfer moves money in two
/// accounts, so a single row cannot describe it) and therefore needs the raw projection
/// (payee/project) as well as the transfer marker; both are materialised here.
///
/// The two legs are *not* in a fixed order: an export may write the incoming leg first and the
/// outgoing leg second, or the other way round, and the legs may even carry different dates (each
/// account gets its own value date). Nothing here infers a leg from the row's position;
/// <see cref="TransactionImportBuilder"/> pairs the legs from the marker itself.
/// </summary>
public static class TransactionCsvParser
{
    public const string TransferIn = "Transfer In";
    public const string TransferOut = "Transfer Out";

    private static readonly string[] RequiredColumns = ["date", "account", "amount"];

    public static ParsedCsvDocument Parse(string? csv)
    {
        var rows = new List<CsvTransactionRow>();
        var errors = new List<string>();

        if (string.IsNullOrWhiteSpace(csv))
            return new ParsedCsvDocument(rows, errors);

        var lines = csv
            .Replace("\r\n", "\n")
            .Replace('\r', '\n')
            .Split('\n');

        var header = FindHeader(lines);
        if (header is null)
        {
            errors.Add("CSV header not found. Expected a column row containing at least 'date', 'account' and 'amount'.");
            return new ParsedCsvDocument(rows, errors);
        }

        var (lineIndex, columns) = header.Value;
        var missing = RequiredColumns.Where(c => !columns.ContainsKey(c)).ToList();
        if (missing.Count > 0)
        {
            errors.Add($"CSV is missing required column(s): {string.Join(", ", missing)}.");
            return new ParsedCsvDocument(rows, errors);
        }

        for (var i = lineIndex + 1; i < lines.Length; i++)
        {
            var raw = lines[i];
            if (string.IsNullOrWhiteSpace(raw))
                continue;

            // A non numeric first cell after the data means a new (repeated) header block.
            if (LooksLikeHeader(raw))
                continue;

            var cells = SplitLine(raw);
            string Get(string name) =>
                columns.TryGetValue(name, out var idx) && idx < cells.Count ? cells[idx].Trim() : string.Empty;

            var dateText = Get("date");
            var account = Get("account");
            var amountText = Get("amount");

            if (!TryParseDate(dateText, Get("time"), out var date))
            {
                errors.Add($"Line {i + 1}: invalid date/time '{dateText} {Get("time")}'.");
                continue;
            }

            if (string.IsNullOrWhiteSpace(account))
            {
                errors.Add($"Line {i + 1}: missing account.");
                continue;
            }

            if (!TryParseAmount(amountText, out var amount))
            {
                errors.Add($"Line {i + 1}: invalid amount '{amountText}'.");
                continue;
            }

            if (amount == 0m)
                continue;

            // Exports are frequently ragged and the header does not always line up with the
            // data: the sample file, for instance, puts the 'Transfer In/Out' marker in the
            // *location* column while card rows use it for the terminal id. So the marker is
            // looked for in every free-text column instead of trusting a single position.
            var project = NullIfEmpty(Get("project"));
            var notes = NullIfEmpty(Get("notes"));
            var location = NullIfEmpty(Get("location"));

            var marker = new[] { project, notes, location, NullIfEmpty(Get("parent")) }
                .FirstOrDefault(v => IsMarker(v, TransferIn) || IsMarker(v, TransferOut));

            // Transfer legs carry no category and no meaningful description: the description is
            // rebuilt from the counterpart account, so the free-text columns are blanked.
            var categoryName = NullIfEmpty(Get("category"));
            if (marker is not null)
            {
                project = null;
                notes = null;
                location = null;
                categoryName = null;
            }
            else if (notes is null && project is not null)
            {
                // Short (card) rows stop one column early: the description sits in 'project'.
                notes = project;
                project = null;
            }

            var payee = NullIfEmpty(Get("payee"));

            rows.Add(new CsvTransactionRow(
                    LineNumber: i + 1,
                    Date: date,
                    AccountName: account,
                    Amount: amount,
                    Currency: NullIfEmpty(Get("currency")) ?? "RUB",
                    CategoryName: categoryName,
                    Payee: payee,
                    Notes: notes,
                    Project: project ?? marker,
                    Location: location,
                    Parent: NullIfEmpty(Get("parent")),
                    ActorName: ResolveActorName(payee),
                    TransferMarker: IsMarker(marker, TransferIn) ? TransferIn
                        : IsMarker(marker, TransferOut) ? TransferOut
                        : null));
        }

        return new ParsedCsvDocument(rows, errors);
    }

    private static (int Index, Dictionary<string, int> Columns)? FindHeader(string[] lines)
    {
        for (var i = 0; i < Math.Min(lines.Length, 20); i++)
        {
            if (!LooksLikeHeader(lines[i]))
                continue;

            var cells = SplitLine(lines[i]);
            var columns = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            for (var c = 0; c < cells.Count; c++)
                columns[Normalize(cells[c])] = c;

            return (i, columns);
        }

        return null;
    }

    private static bool LooksLikeHeader(string line)
    {
        var cells = SplitLine(line);
        if (cells.Count < 3)
            return false;

        var normalized = cells.Select(Normalize).ToHashSet(StringComparer.OrdinalIgnoreCase);
        return normalized.Contains("date") && normalized.Contains("amount");
    }

    private static string Normalize(string value) =>
        value.Trim().Trim('"').Replace("_", " ").ToLowerInvariant();

    private static string? NullIfEmpty(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    /// <summary>
    /// Minimal RFC4180-ish splitter: understands double quoted fields with escaped quotes
    /// (<c>""</c>) and commas inside quotes.
    /// </summary>
    internal static List<string> SplitLine(string line)
    {
        var cells = new List<string>();
        var current = new System.Text.StringBuilder();
        var inQuotes = false;

        for (var i = 0; i < line.Length; i++)
        {
            var ch = line[i];

            if (inQuotes)
            {
                if (ch == '"')
                {
                    if (i + 1 < line.Length && line[i + 1] == '"')
                    {
                        current.Append('"');
                        i++;
                    }
                    else
                    {
                        inQuotes = false;
                    }
                }
                else
                {
                    current.Append(ch);
                }

                continue;
            }

            switch (ch)
            {
                case '"':
                    inQuotes = true;
                    break;
                case ',':
                    cells.Add(current.ToString());
                    current.Clear();
                    break;
                default:
                    current.Append(ch);
                    break;
            }
        }

        cells.Add(current.ToString());
        return cells;
    }

    internal static bool TryParseAmount(string value, out decimal amount)
    {
        amount = 0m;
        if (string.IsNullOrWhiteSpace(value))
            return false;

        var cleaned = value.Trim().Replace(" ", string.Empty).Replace("\u00a0", string.Empty);

        // Handle both 1,234.56 and 1.234,56
        var lastComma = cleaned.LastIndexOf(',');
        var lastDot = cleaned.LastIndexOf('.');
        if (lastComma > lastDot)
        {
            cleaned = cleaned.Replace(".", string.Empty).Replace(',', '.');
        }
        else
        {
            cleaned = cleaned.Replace(",", string.Empty);
        }

        return decimal.TryParse(
            cleaned,
            System.Globalization.NumberStyles.Number,
            System.Globalization.CultureInfo.InvariantCulture,
            out amount);
    }

    internal static bool TryParseDate(string dateText, string timeText, out DateTime date)
    {
        date = default;
        if (string.IsNullOrWhiteSpace(dateText))
            return false;

        var text = dateText.Trim();
        if (!string.IsNullOrWhiteSpace(timeText))
            text = $"{text} {timeText.Trim()}";

        var formats = new[]
        {
            "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd",
            "dd.MM.yyyy HH:mm:ss", "dd.MM.yyyy HH:mm", "dd.MM.yyyy",
            "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "dd/MM/yyyy"
        };

        if (DateTime.TryParseExact(text, formats, System.Globalization.CultureInfo.InvariantCulture,
                System.Globalization.DateTimeStyles.None, out date))
            return true;

        return DateTime.TryParse(text, System.Globalization.CultureInfo.InvariantCulture,
            System.Globalization.DateTimeStyles.None, out date);
    }

    /// <summary>
    /// The importer attributes every transaction to a family member. The bank export puts the
    /// person who made the movement in the <c>payee</c> column, but that column also holds
    /// merchant names (<c>OOO 9360</c>) and stray owner labels (<c>ali</c> for a refund), so the
    /// value is only trusted when it looks like a personal name.
    /// </summary>
    public static string? ResolveActorName(string? payee)
    {
        var name = NullIfEmpty(payee);
        if (name is null)
            return null;

        // Corporate payees carry a legal-form prefix (OOO/Ltd/…).
        if (CorporatePrefixes.Any(p => name.StartsWith(p, StringComparison.OrdinalIgnoreCase)))
            return null;

        // Personal names are a single short word; anything with digits or punctuation is a merchant.
        if (name.Length > 32 || name.Any(c => char.IsDigit(c) || char.IsPunctuation(c) || char.IsSymbol(c)))
            return null;

        return name;
    }

    private static readonly string[] CorporatePrefixes =
    [
        "OOO", "ООО", "OAO", "ОАО", "PAO", "ПАО", "АО", "ZAO", "ЗАО", "IP ", "ИП ", "LLC", "LTD", "INC"
    ];

    /// <summary>Case/space-insensitive comparison used to detect transfer marker rows.</summary>
    public static bool IsMarker(string? value, string marker) =>
        value is not null && string.Equals(value.Trim(), marker, StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// True when the row is one leg of a transfer. The classification comes from the marker
    /// alone: never infer it from the sign of the amount or from the order of the rows in the
    /// file, because both legs appear in either order (and each leg's sign belongs to its own
    /// account, not to the transfer).
    /// </summary>
    public static bool IsTransferLeg(this CsvTransactionRow row) =>
        IsMarker(row.TransferMarker, TransferIn) || IsMarker(row.TransferMarker, TransferOut);
}
