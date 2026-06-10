# Observability from the terminal

## Purpose

Read Cloud Functions logs and App Check / Firestore metrics for `omw-ec087`
without the Firebase console. This closes the browser round-trip for most
smoke-test verification. Read when you need to confirm a function ran, inspect a
structured log payload, or check attestation/Firestore metrics.

**Auth prerequisite:** `gcloud auth login` as the project Owner Google account.
`gcloud config get-value project` is unset by convention — always pass
`--project=omw-ec087` explicitly.

---

## Cloud Functions structured logs — `gcloud logging`

Cloud Functions (v2 → Cloud Run) log under
`logName=projects/omw-ec087/logs/run.googleapis.com%2Fstdout`. Full structured
JSON payloads are preserved, including any fields passed to `logger.info({...})`
(`uid`, `fn`, etc.).

```bash
# Most recent N entries across all functions
gcloud logging read 'resource.type="cloud_run_revision"' \
  --project=omw-ec087 --limit=20 --freshness=1h \
  --format="value(timestamp,resource.labels.service_name,severity,jsonPayload.message)"

# One specific callable (service names are lowercased Cloud Run service IDs)
gcloud logging read 'resource.type="cloud_run_revision" AND resource.labels.service_name="completeonboarding"' \
  --project=omw-ec087 --limit=10 --freshness=1d --format=json

# Errors only, last 2h
gcloud logging read 'resource.type="cloud_run_revision" AND severity>=ERROR' \
  --project=omw-ec087 --limit=50 --freshness=2h --format=json
```

**Service-name lowercasing:** the Cloud Run service id is the lowercased
TypeScript export name — `completeOnboarding` → `completeonboarding`,
`seedReferenceData` → `seedreferencedata`, `onPersonCreate` → `onpersoncreate`,
etc. All deployed functions follow this pattern.

---

## App Check / Firestore metrics — Cloud Monitoring REST

There is no dedicated gcloud subcommand; hit the REST API with the cached token.

```bash
END=$(date -u +%Y-%m-%dT%H:%M:%SZ)
START=$(date -u -v-2d +%Y-%m-%dT%H:%M:%SZ)
/usr/bin/curl -s --get "https://monitoring.googleapis.com/v3/projects/omw-ec087/timeSeries" \
  --data-urlencode 'filter=metric.type="firebaseappcheck.googleapis.com/services/verdict_count"' \
  --data-urlencode "interval.startTime=$START" \
  --data-urlencode "interval.endTime=$END" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -o /tmp/appcheck.json

python3 -c "
import json
d=json.load(open('/tmp/appcheck.json'))
tallies={}
for ts in d.get('timeSeries',[]):
    ml=ts.get('metric',{}).get('labels',{}); rl=ts.get('resource',{}).get('labels',{})
    key=(rl.get('service_id','?'), ml.get('security','?'), ml.get('result','?'))
    n=sum(int(p['value'].get('int64Value',0)) for p in ts.get('points',[]))
    tallies[key]=tallies.get(key,0)+n
for k,v in sorted(tallies.items()): print(f'{k[0]:40s} {k[1]:10s} {k[2]:8s} {v}')
"
```

Useful Firestore metric types (same REST pattern): `…/api/request_count`,
`…/document/{read,write,delete}_count`, `…/rules/evaluation_count`,
`…/api/request_latencies` (DISTRIBUTION). See [app-check.md](app-check.md) for
the label semantics.

---

## Firebase Management (apps, config) — Firebase REST

```bash
/usr/bin/curl -s "https://firebase.googleapis.com/v1beta1/projects/omw-ec087/iosApps" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "X-Goog-User-Project: omw-ec087"
```

The `X-Goog-User-Project` header is required — ADC tokens from `gcloud auth
login` carry no quota project by default.

---

## What's NOT reachable (and the workaround)

| Surface | Blocker | Workaround |
|---|---|---|
| GA4 event counts | cached token lacks `analytics.readonly` scope | re-auth with `--scopes=…,analytics.readonly`, or enable BigQuery export (next-day), or use Analytics DebugView |
| Crashlytics crashes/non-fatals | no public REST API, no Cloud Monitoring metric | enable Crashlytics → BigQuery export (daily batch), or use the console |

---

## Gotchas

1. **Some terminal tooling auto-summarises long JSON responses.** Always redirect
   curl to `/tmp/*.json` and parse with `python3`; never inline-pipe a long
   response.
2. **`gcloud config get-value project` is unset.** Pass `--project=omw-ec087` on
   every `gcloud` call.
3. **Use `/usr/bin/curl`** (not a shell alias) for the metric/REST calls.
