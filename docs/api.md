# API reference

All endpoints are under `/api`. Requests and responses are JSON; times are ISO 8601 in UTC.
The design rules behind them are in [PLAN.md §4](../PLAN.md#4-api). In Development the API also
serves Swagger UI at http://localhost:5000/swagger ([development guide](development.md)).

## Endpoints

| Method | Path | Behavior |
|--------|------|----------|
| POST | `/api/employees` `{name}` | Create; 201 with `Location`; 422 empty name or over 100 characters, 409 duplicate |
| GET  | `/api/employees` | List with the active entry (or `null`) |
| GET  | `/api/employees/{id}` | One employee with the active entry; 404 unknown |
| POST | `/api/employees/{id}/timer/start` `{description}` | 201 with `Location`; 409 already running; 404 unknown employee; 422 empty description or over 500 characters |
| POST | `/api/employees/{id}/timer/stop` | 200 with the closed entry; 409 nothing running (also for the loser of two concurrent stops); 404 unknown employee |
| GET  | `/api/employees/{id}/timer` | The running entry; 404 unknown employee or nothing running |
| GET  | `/api/reports?from=&to=&employeeId=` | Entries and total seconds per employee; 422 if `from >= to` or the period is over 366 days; 404 unknown employee |

## Reports

- The period is half-open: `[from, to)`. An entry is included if it overlaps the period, and its
  duration is clipped to it.
- A running entry counts up to the current time, also clipped. It is not listed for a period
  that starts after now.
- `totals` has one row per employee (or only the filtered one), with 0 when there are no entries.
- Entries are ordered by start time.

Report for the last 7 days (bash):

    curl "http://localhost:8080/api/reports?from=$(date -u -d '7 days ago' +%FT%TZ)&to=$(date -u +%FT%TZ)"

## Errors

Errors are RFC 7807 problem details (`application/problem+json`), whatever the `Accept` header
says. Business rules throw `AppException` subclasses in `Services/`, and one `IExceptionHandler`
maps them to responses:

| Status | Meaning |
|--------|---------|
| 404 | Unknown employee, or no running timer for `GET …/timer` |
| 409 | Duplicate employee name, timer already running, or nothing to stop |
| 422 | Validation failed; `errors` names the field |

Missing or malformed query parameters (for example no `from`) give 400.
