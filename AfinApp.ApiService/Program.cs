using System.IdentityModel.Tokens.Jwt;
using AfinApp.Data.Context;
using AfinApp.Data.Shared;
using Carter;
using FluentValidation;
using Scalar.AspNetCore;

public class Program
{
    public static void Main(string[] args)
    {
        var assembly = typeof(Program).Assembly;
        var builder = WebApplication.CreateBuilder(args);
        var corsPolicy = "AllowFrontend";

        var configuration = builder.Configuration;
        // Add services to the container.
        // Learn more about configuring OpenAPI at https://aka.ms/aspnet/openapi
        builder.Services.AddOpenApi();

        // Add services to the container.
        builder.Services.AddProblemDetails();

        // Add CORS configuration
        builder.Services
            .AddCors(options =>
                {
                    options.AddPolicy(corsPolicy, policy =>
                            {
                                var cors = Environment.GetEnvironmentVariable("WEB_FRONTEND_CORS");

                                // Aspire seeds parameters from user-secrets; a mistyped value (e.g. the
                                // auto-generated parameter *name* instead of a URL) must not silently
                                // disable CORS. Keep only absolute http(s) origins and warn about the rest.
                                var urls = (cors ?? string.Empty)
                                    .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                                    .Where(u => Uri.TryCreate(u, UriKind.Absolute, out var uri) &&
                                                (uri.Scheme == Uri.UriSchemeHttp || uri.Scheme == Uri.UriSchemeHttps))
                                    .ToArray();

                                if (urls.Length == 0)
                                {
                                    // Last resort so the frontend keeps working in local development.
                                    urls = ["http://localhost:3000"];
                                    Console.WriteLine(
                                        $"WARNING: WEB_FRONTEND_CORS ('{cors}') contains no valid origin; " +
                                        $"falling back to {string.Join(", ", urls)}.");
                                }

                                policy.WithOrigins(urls)
                                    .AllowAnyHeader()
                                    .AllowAnyMethod();
                            });
                });

        builder.Services.AddCarter();
        builder.Services.AddControllers();
        builder.Services.AddEndpointsApiExplorer();
        builder.Services.AddAuthorization();
        builder.Services.AddAuthentication()
            .AddKeycloakJwtBearer("keycloak", realm: configuration["Keycloak:Realm"] ?? "apiservice", options =>
                    {
                        var cfg = configuration.GetSection("Keycloak");
                        var keycloak = cfg["Url"] ?? "";
                        var keycloakRealm = cfg["Realm"] ?? "";
                        var keycloakURL = keycloak + "/realms/" + keycloakRealm;
                        var clientSecret = cfg["Secret"];
                        cfg["BaseEndpoint"] = keycloakURL;
                        cfg["ClientSecret"] = clientSecret;
                        // For development only - disable HTTPS metadata validation
                        // In production, use explicit Authority configuration instead
                        if (builder.Environment.IsDevelopment())
                        {
                            options.RequireHttpsMetadata = false;
                        }
                        options.Authority = keycloakURL;
                        options.Audience = cfg["Audience"];
                        options.TokenValidationParameters.NameClaimType = JwtRegisteredClaimNames.Name;
                    });

        builder.Services.AddAuthorizationBuilder();

        builder.Services.AddValidatorsFromAssembly(assembly);

        builder.AddServiceDefaults();
        builder.AddNpgsqlDbContext<AfinAppContext>(Const.db);
        builder.Services.AddScoped<IUsersContext, AfinAppContext>();
        builder.Services.AddScoped<IFamilyRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<IFamilyContext, AfinAppContext>();
        builder.Services.AddScoped<IAccountContext, AfinAppContext>();
        builder.Services.AddScoped<IAccountRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<ITransactionContext, AfinAppContext>();
        builder.Services.AddScoped<ITransactionRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<ICategoryContext, AfinAppContext>();
        builder.Services.AddScoped<ICategoryRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<IAssetContext, AfinAppContext>();
        builder.Services.AddScoped<IAssetRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<IAssetPriceRelevantContext, AfinAppContext>();
        builder.Services.AddScoped<IHoldingContext, AfinAppContext>();
        builder.Services.AddScoped<IHoldingRelevantContext, AfinAppContext>();
        // "delete all my records" spans every private table at once
        builder.Services.AddScoped<IDataPurgeContext, AfinAppContext>();

        builder.Services.AddMediator(options => options.ServiceLifetime = ServiceLifetime.Transient);
        builder.Services.AddHttpContextAccessor();
        builder.Services.AddScoped<AfinApp.ApiService.Features.Users.ICurrentUserAccessor,
            AfinApp.ApiService.Features.Users.HttpCurrentUserAccessor>();
        builder.Services.AddScoped<AfinApp.ApiService.Features.Users.IFamilyResolver,
            AfinApp.ApiService.Features.Users.FamilyResolver>();
        builder.Services.AddScoped<AfinApp.ApiService.Features.Users.IFamilyLookup,
            AfinApp.ApiService.Features.Users.FamilyLookup>();
        // Every private record stores the Keycloak subject of its owner; reads filter on it.
        builder.Services.AddScoped<AfinApp.ApiService.Features.Users.IOwnerAccessor,
            AfinApp.ApiService.Features.Users.OwnerAccessor>();
        builder.Services.AddScoped<AfinApp.ApiService.Features.Transactions.ITransactionActorGuard,
            AfinApp.ApiService.Features.Transactions.TransactionActorGuard>();

        var app = builder.Build();

        // resolve problem with DateTime not being added to Postgresql
        AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);

        // Configure the HTTP request pipeline.
        if (app.Environment.IsDevelopment())
        {
            app.MapOpenApi();
            app.MapScalarApiReference();
        }
        else // prod inv
        {
            app.UseHttpsRedirection();
        }

        // Add CORS middleware - must run before authentication/authorization and before
        // routing, otherwise preflight requests are answered by the auth middleware (401) and
        // the browser never sees the Access-Control-Allow-* headers.
        app.UseCors(corsPolicy);

        app.UseAuthentication();
        app.UseAuthorization();

        app.MapControllers();
        app.MapCarter();
        app.MapDefaultEndpoints();

        app.Run();
    }
}