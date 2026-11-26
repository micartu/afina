-- Runs against POSTGRES_DB (AfinAppDB) on first initialisation only.
-- Keycloak uses its own database so realm/user data stays separate from app data.
CREATE DATABASE keycloakdb;