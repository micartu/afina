import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
import * as schema from "./schema";
import * as authSchema from "./authjs-schema";

// AFINAPPDB_URI is injected by Aspire (WithReference(database)). When the frontend
// is started directly (npm run dev), fall back to POSTGRESDB_URI/DATABASE_URL from .env.local.
const connectionString = (
    process.env.AFINAPPDB_URI ??
    process.env.POSTGRESDB_URI ??
    process.env.DATABASE_URL
) as string;

const client = postgres(connectionString);

// The NextAuth DrizzleAdapter expects the Auth.js table/column names
// (account.provider/providerAccountId/..., session.sessionToken/..., user.emailVerified as timestamp).
export const db = drizzle(client, { schema });
export const authDb = drizzle(client, { schema: { ...authSchema } });