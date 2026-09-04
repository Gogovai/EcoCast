# Database

Database changes will be managed through EF Core migrations owned by `EcoCast.Infrastructure`. Supabase PostgreSQL is the production-compatible target. Keep migration generation, review, and deployment separate from application startup so schema changes are explicit and reversible.
