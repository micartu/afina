using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace AfinApp.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddRecordOwnership : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "KeycloakSubject",
                table: "Users",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "OwnerId",
                table: "Users",
                type: "text",
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "OwnerId",
                table: "Transactions",
                type: "text",
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "OwnerId",
                table: "Families",
                type: "text",
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "OwnerId",
                table: "Categories",
                type: "text",
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "OwnerId",
                table: "Accounts",
                type: "text",
                nullable: false,
                defaultValue: "");

            // Records written before ownership existed belong to nobody yet, and an unowned row is
            // invisible to every user. The pre-ownership database effectively belonged to a single
            // household, so the whole existing dataset is handed to that family's account instead
            // of disappearing after the upgrade. Only a database with exactly one family is
            // unambiguous — with several, rows were already mixed and are left unowned rather than
            // guessed at.
            //
            // The caller's Keycloak subject is not stored yet, so the family owner gets an
            // "owner:<family id>" placeholder. The next request from that user re-stamps every row
            // with their real subject (see AfinApp.ApiService/Features/Users/FamilyResolver.cs,
            // OwnerClaim).
            migrationBuilder.Sql(
                """
                UPDATE "Families" f
                SET "OwnerId" = 'owner:' || f."Id"::text
                WHERE f."Id" = (SELECT "Id" FROM "Families" LIMIT 1)
                  AND (SELECT COUNT(*) FROM "Families") = 1;
                """);

            migrationBuilder.Sql(
                """
                UPDATE "Users" SET "OwnerId" = "FamilyId"::text
                WHERE "OwnerId" = '' AND "FamilyId" IN (SELECT "Id" FROM "Families" WHERE "OwnerId" <> '');
                """);

            migrationBuilder.Sql(
                """
                UPDATE "Accounts" SET "OwnerId" = "FamilyId"::text
                WHERE "OwnerId" = '' AND "FamilyId" IN (SELECT "Id" FROM "Families" WHERE "OwnerId" <> '');
                """);

            // Transactions reach their owner through the account; categories have no family
            // column, so they inherit the owner of the family that used them.
            migrationBuilder.Sql(
                """
                UPDATE "Transactions" t SET "OwnerId" = a."OwnerId"
                FROM "Accounts" a
                WHERE t."AccountId" = a."Id" AND t."OwnerId" = '' AND a."OwnerId" <> '';
                """);

            migrationBuilder.Sql(
                """
                UPDATE "Categories" c SET "OwnerId" = f."OwnerId"
                FROM "Families" f
                WHERE c."OwnerId" = '' AND f."OwnerId" <> '';
                """);

            migrationBuilder.CreateIndex(
                name: "IX_Users_KeycloakSubject",
                table: "Users",
                column: "KeycloakSubject",
                unique: true,
                filter: "\"KeycloakSubject\" IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_Users_OwnerId",
                table: "Users",
                column: "OwnerId");

            migrationBuilder.CreateIndex(
                name: "IX_Transactions_OwnerId",
                table: "Transactions",
                column: "OwnerId");

            migrationBuilder.CreateIndex(
                name: "IX_Families_OwnerId",
                table: "Families",
                column: "OwnerId");

            migrationBuilder.CreateIndex(
                name: "IX_Categories_OwnerId",
                table: "Categories",
                column: "OwnerId");

            migrationBuilder.CreateIndex(
                name: "IX_Accounts_OwnerId",
                table: "Accounts",
                column: "OwnerId");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Users_KeycloakSubject",
                table: "Users");

            migrationBuilder.DropIndex(
                name: "IX_Users_OwnerId",
                table: "Users");

            migrationBuilder.DropIndex(
                name: "IX_Transactions_OwnerId",
                table: "Transactions");

            migrationBuilder.DropIndex(
                name: "IX_Families_OwnerId",
                table: "Families");

            migrationBuilder.DropIndex(
                name: "IX_Categories_OwnerId",
                table: "Categories");

            migrationBuilder.DropIndex(
                name: "IX_Accounts_OwnerId",
                table: "Accounts");

            migrationBuilder.DropColumn(
                name: "KeycloakSubject",
                table: "Users");

            migrationBuilder.DropColumn(
                name: "OwnerId",
                table: "Users");

            migrationBuilder.DropColumn(
                name: "OwnerId",
                table: "Transactions");

            migrationBuilder.DropColumn(
                name: "OwnerId",
                table: "Families");

            migrationBuilder.DropColumn(
                name: "OwnerId",
                table: "Categories");

            migrationBuilder.DropColumn(
                name: "OwnerId",
                table: "Accounts");
        }
    }
}
