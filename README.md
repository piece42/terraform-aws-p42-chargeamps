# terraform-aws-p42-chargeamps

Infrastructure for the multitenant Charge Amps piece (`lambda-cs-p42-chargeamps`). One instance per AWS account.

## What it deploys

- Lambdas: `ChargeAmpsMgmt`, `ChargeAmpsDispatcher`, `ChargeAmpsPollWorker`, `ChargeAmpsHistoryWorker`
  (the last three from one `ChargeAmp42Worker` package), `ChargeAmpsEventHandler`, `ChargeAmpsApi`.
- EventBridge Scheduler (dispatcher) and a PAL bus rule (`PlaceOfUseCreated`, `PlaceOfUseUpdated`, `LocationCreated`, `LocationUpdated`).
- SQS queues `ChargeAmpsPoll` and `ChargeAmpsHistory`, each with a dead-letter queue.
- DynamoDB `ChargeAmps` (data) and `ChargeAmpsAccounts` (logins, KMS-encrypted tokens).
- KMS key `alias/pal-chargeamps-credentials`. No Secrets Manager.
- SSM parameters under `/pal/chargeamps/`.
- HTTP API `/chargeamps/v1` from `openapi/chargeamps.yaml` (IAM/SigV4). No callbacks API.
- Optional Control Panel plugin and datalake.

## Before applying

The build pipeline (`terraform-github-p42_build`) must have uploaded the versions in `lambda_versions` (locals.tf) of `ChargeAmp42Mgmt`,
`ChargeAmp42Worker`, `ChargeAmp42EventHandler` and `ChargeAmp42Api` to the artifact bucket.

## After the first apply

1. Set the shared API key:
   `aws ssm put-parameter --name /pal/chargeamps/api-key --type SecureString --overwrite --value <key>`
2. Add each login (SigV4): `PUT /management/accounts/{locationid}/credentials` with `{"email","password"}`.
3. Optionally set `PUT /management/locations/{locationid}/settings`
   (`enabled`, `fetchHistory`, `historyDays`, `retentionDays`).
4. Check `GET /management/accounts` after one poll interval.
5. Compare a stored session with the Charge Amps app. If times are 1-2 hours off, set `/pal/chargeamps/api-time-zone`
   to `Europe/Stockholm`.

RFID tags are managed live in Charge Amps through `/management/locations/{locationid}/rfids` (list, get, create,
revoke). They belong to the login's Charge Amps organisation, which the adapter looks up itself. The login needs the
corresponding rights in Charge Amps. See `openapi/chargeamps.yaml`.

## API key mode

`chargeamps_api_key_mode` chooses between `shared` (default) and `per_login`, for API licence reasons. In `shared` a
login's own key is used when it has one, with the shared key as fallback. In `per_login`:

- Give each login's key as `apiKey` with `PUT .../credentials` (or `.../tokens`), and replace it with
  `PUT /management/accounts/{locationid}/apikey`. Keys are stored KMS-encrypted in `ChargeAmpsAccounts`.
- The SSM parameter `/pal/chargeamps/api-key` is still created but not used.
- To move an existing deployment: load every login's key while still `shared`, then change the variable and apply.

## Changing the API key

This section is about mode `shared`.

Save the new value over `/pal/chargeamps/api-key`. No `terraform apply` is needed, and Terraform never overwrites it.
The Lambdas cache the key and read it again when Charge Amps rejects it. A wrong key marks no login as failed; it
raises the `SystemIssueEvent` `ChargeAmpsApiKeyInvalid`.

## Main variables

See `variables.tf` and `examples/example.tf`.

| Variable | Default | Meaning |
|---|---|---|
| `chargeamps_poll_interval_minutes` | 15 | 5, 10 or 15 |
| `chargeamps_default_retention_days` | 90 | Retention of a new login |
| `chargeamps_poll_worker_concurrency` | 20 | Logins polled at once, throttles calls to Charge Amps |
| `chargeamps_history_worker_concurrency` | 2 | History months fetched at once |
| `enable_data_lake` / `data_lake_config` | off | Firehose to Parquet with a Glue table |

## Capacity

With 1,000 logins and 2 chargers each, one run is about 5,000 Charge Amps calls (6 per second at 15 minutes,
17 at 5 minutes). Watch for dropped polls ("the workers are behind") and raise the concurrency if they appear.
This is an estimate and has not been load tested.

## Operations

- No CloudWatch alarms are created. Watch the two dead-letter queues and the Lambda errors.
- Credential parameters are created by the API, not by Terraform. `terraform destroy` leaves them behind.
- `ChargeAmpsAccounts` has deletion protection.
- The management Lambda may delete single items (`dynamodb:DeleteItem`, policy `data_delete` in `iam.tf`) and batches of them, used by `DELETE /management/accounts/{locationid}?purge=true`.
- `/pal/chargeamps/base-url` must be an absolute https URL without user name or password.
