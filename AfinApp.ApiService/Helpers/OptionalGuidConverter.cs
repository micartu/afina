using System.Text.Json;
using System.Text.Json.Serialization;

namespace AfinApp.ApiService.Helpers;

/// <summary>
/// Reads a <see cref="Guid"/> that a client may have left empty.
///
/// An import has no family to name, so the CLI posted <c>"familyId": ""</c> — and the whole
/// request was rejected while binding the parameter, before any handler ran:
/// <c>The JSON value is not in a supported Guid format. Path: $.familyId</c>. A blank string is
/// the same statement as a missing field, so it is read as "not given" instead of as an error.
/// A value that is present and malformed is still rejected.
/// </summary>
public sealed class OptionalGuidConverter : JsonConverter<Guid?>
{
    public override Guid? Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        switch (reader.TokenType)
        {
            case JsonTokenType.Null:
                return null;
            case JsonTokenType.String:
                var text = reader.GetString();
                if (string.IsNullOrWhiteSpace(text))
                    return null;
                if (Guid.TryParse(text, out var parsed))
                    return parsed;
                throw new JsonException($"'{text}' is not a valid GUID.");
            default:
                // a GUID written without quotes is still a GUID
                return reader.GetGuid();
        }
    }

    public override void Write(Utf8JsonWriter writer, Guid? value, JsonSerializerOptions options)
    {
        if (value is { } id)
            writer.WriteStringValue(id);
        else
            writer.WriteNullValue();
    }
}
