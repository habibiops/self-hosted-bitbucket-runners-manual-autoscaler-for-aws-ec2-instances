# Bitbucket Cloud Docker runners

Each Compose replica registers a separate workspace runner using
Bitbucket's [public runner API](https://developer.atlassian.com/cloud/bitbucket/rest/api-group-pipelines/#api-workspaces-workspace-pipelines-config-runners-post)
and removes it when stopped. The name defaults to `ec2`; set `RUNNER_NAME` in `runner.env` to change it (maximum 50
characters). Replicas share the configured name but have distinct UUIDs. This is manual scaling, not workload-driven
autoscaling; Atlassian also offers
a [Kubernetes autoscaler](https://support.atlassian.com/bitbucket-cloud/docs/autoscaler-for-runners-on-kubernetes/).

## Requirements and security

- A Linux Docker host with Docker Compose v2;
  see [Atlassian's runner requirements](https://support.atlassian.com/bitbucket-cloud/docs/runners/), including at least
  8 GB RAM and 512 MB per runner container. Builds need additional resources.
- Docker socket access is effectively **root access to the host**. Runner jobs and users who can control Docker must be
  trusted. Use a dedicated, isolated host, restrict network access and keep Docker and the host patched. The read-only
  container logs mount does not mitigate socket access. Do not use this host for untrusted pull requests or sensitive
  workloads.
- All replicas receive the same powerful management credential, visible to Docker administrators. Restrict access to
  Docker and the credential file, never commit it, and rotate a compromised token. Runner OAuth secrets are not
  deliberately logged, but are visible in container environment variables.
- `/tmp` is shared with the host and other runners because build containers need the same paths. Do not treat it as an
  isolation boundary. The log path assumes Docker's default data directory and JSON logging configuration.

- Use a workspace access token as `ACCESS_TOKEN`; workspace access tokens require Bitbucket Premium. The token must be
  authorized to read the workspace and create and delete its runners. Atlassian documents `runner:write` for the runner
  endpoints, but its API specification does not explicitly list workspace access tokens among the supported
  authentication types; verify token permissions and endpoint compatibility in your workspace before relying on this
  setup.

## Start and scale

1. Copy `runner.env.example` to `runner.env`, set the workspace slug and `ACCESS_TOKEN`, and run `chmod 600 runner.env`.
   Alternatively, the Bash wrapper can fetch the token from Secrets Manager as described below. Existing installations
   must rename `ACESS_TOKEN` or `AUTH_TOKEN` to `ACCESS_TOKEN` in `runner.env`. This implementation registers workspace
   runners only.
2. Start three independent replicas:

   ```sh
   docker compose up -d --build --scale runner=3
   docker compose logs -f runner
   ```

3. Confirm the runners are online in Bitbucket and have the custom labels `aws` and `ec2`. To override these defaults,
   set `RUNNER_LABELS` in `runner.env` to a JSON array of non-empty strings, for example
   `RUNNER_LABELS=["team", "staging"]`; use `[]` for no custom labels. Invalid or empty values stop startup. Configure
   pipeline steps with matching labels, for example `runs-on: [self.hosted, linux, aws, ec2]` for the defaults.

Use `docker compose up -d --scale runner=5` to change the replica count, or `docker compose down` to stop all replicas.
Wait for jobs to finish before scaling down: stopping a runner can interrupt its job. A graceful stop signals the runner
and attempts to delete its registration; failed deletion, forced termination, host failure, or an interrupted
registration can leave stale runners. Check Bitbucket and remove stale registrations manually. A restart registers a new
runner. Persistent registration failures will cause retries under Compose's restart policy.

Compose explicitly sends `SIGTERM` so the wrapper can stop the runner and delete its registration. After updating,
recreate containers with `docker compose up -d --build --force-recreate`; check `docker compose logs runner` for
`Bitbucket: delete runner (DELETE)` after a graceful stop. A second Ctrl+C, a timeout, or other forced termination can
prevent cleanup; remove any stale registrations manually.

Startup logs identify the API operation, HTTP status and curl exit code on failure. Response bodies are omitted by
default because they may contain credentials. An HTTP 400 indicates Bitbucket rejected the request; check which
operation failed and verify the workspace, token permissions and API compatibility. Rebuild with
`docker compose up --build` after changing the script. Avoid sharing credentials when seeking support.

Temporarily add `DEBUG=1` to `runner.env` and recreate the container to log all Bitbucket API response bodies, including
successful responses and errors. JSON responses are pretty-printed; non-JSON responses are shown as received. These are
unredacted and include runner OAuth secrets; protect Docker logs, sanitize them before sharing, and remove the setting
afterward. The exact cause of a 400 cannot be determined from the status alone.

To update, run `docker compose build --pull` and recreate the service. The default image uses Atlassian's `7` tag; set
`RUNNER_IMAGE` to an approved version or digest for controlled upgrades. The wrapper requires a Debian-based runner
image with the upstream entrypoint path; test image updates before production. Override `RUNNER_ENV_FILE` if the
credentials file is elsewhere (relative paths are relative to `compose.yaml`).
