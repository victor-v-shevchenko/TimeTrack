# Development and configuration

How to work on TimeTrack in the dev container, run the tests, and how configuration and secrets
are handled. To only run the app, the [Quick start](../README.md#quick-start) needs nothing but
Docker. The full design is in [PLAN.md](../PLAN.md) (§6 configuration, §7 Compose, §8 dev container).

## Dev container

Prerequisites: Docker and VS Code with the Dev Containers extension.

1. Copy `.devcontainer/.env.example` to `.devcontainer/.env` and edit `POSTGRES_PASSWORD`.
2. "Dev Containers: Reopen in Container". The first start restores packages and installs browsers
   for the Playwright MCP server (several hundred MB), so it can take a while on a slow network.
   If a step fails, the others still run; see `/tmp/post-create.log` and re-run
   `bash .devcontainer/post-create.sh`.
3. Dev loop, inside the container (`/workspace`):

       dotnet watch --project backend/TimeTrack.Api     # API on :5000, Swagger UI at http://localhost:5000/swagger
       cd frontend && npm start                         # ng serve on :4200, proxies /api to :5000

4. Tests:

       dotnet test backend       # needs the db service of the dev container
       cd frontend && npm test   # Vitest

The dev database (`pgdata-dev`) is separate from the Compose stack (`pgdata`). Swagger UI is only
enabled in Development, so it is not available at :8080.

Claude Code sessions, memory, settings and login are kept in the `claude-state` volume and survive
container rebuilds. The volume holds login credentials, so do not share or export it. Deleting it
(for example with `docker compose down -v` on the dev container project) deletes all of them.

More commands (migrations, browser checks with Playwright MCP) are in
[CLAUDE.md](../CLAUDE.md#commands).

## Configuration and secrets

Nothing secret is committed. Details in [PLAN.md §6](../PLAN.md#6-configuration-and-secrets).

- Credentials come from environment variables: `.env` for the Compose stack and
  `.devcontainer/.env` for the dev container. Both are gitignored; the `.env.example` files hold
  placeholders. A missing `.env` makes Compose fail immediately with a hint.
- The connection string is built in `.env` from the same variables and passed to Compose as a
  secret. It is mounted at `/run/secrets/ConnectionStrings__Default` and read with
  `AddKeyPerFile("/run/secrets", optional: true)`, so it is not visible in `docker inspect` or the
  container environment. Postgres reads its password from `/run/secrets/db_password`.
- Local Compose secrets are plain bind-mounted files, not encrypted. They keep credentials out of
  the repo, the images and the environment. A real deployment would use a secret store behind the
  same configuration key.
- The password is applied only when Postgres initializes its volume. After changing it, run
  `docker compose down -v`. **This deletes all data in the volume.**
- To run the API outside Docker, set `ConnectionStrings__Default` as an environment variable.
  The API fails at startup if the connection string is missing, and never logs it.
- CI uses a throwaway `postgres:17` service container with trust authentication, so its
  connection string has no password ([workflow](../.github/workflows/ci.yml)).
