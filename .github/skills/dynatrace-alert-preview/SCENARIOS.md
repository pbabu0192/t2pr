# Scenario recipe template

Copy and adapt for your app. Placeholders in `<angle brackets>`. Run with the app stack up and
capture on. Give every scenario a unique needle (an id such as `orderId`, or a file name) so
`scenarios.tsv` can find its logs. If the app never logs the raw payload, use a log fragment such
as `phase=[parse]` as the needle for an unreadable message.

Publish a message (Kafka example):

```bash
F=<path/to/sample-message.json>
jq -c '.<order>.orderId="ORD-0001"' $F \
  | docker compose -p <project> -f <compose-file> exec -T kafka \
      kafka-console-producer --bootstrap-server kafka:29092 --topic <input-topic>
```

| Scenario | Payload change | Expected alert |
| --- | --- | --- |
| Happy path | none | none |
| Validation failure | `(.<order>.<field>)="<invalid value>"` | `<VALIDATION_FAILED>` |
| Unreadable payload | publish the text `not-json-<tag>` | `<PARSE_FAILED>`, `{orderId}` unresolved |
| Downstream 4xx | WireMock stub below, then publish that orderId | `<DOWNSTREAM_CALL_FAILED>` |
| Bad file upload | `printf 'garbage,header\n' > <out>/bad.csv`, then upload it the way your app ingests files | `<FILE_VALIDATION_FAILED>` |

Downstream stub (priority 1 beats the default mapping). Note the id and delete it afterwards:

```bash
curl -s -X POST localhost:<wiremock-port>/__admin/mappings -H 'Content-Type: application/json' -d '{
  "priority": 1,
  "request": {"method": "POST", "urlPathPattern": "<.*/api/v1/orders>", "bodyPatterns": [{"contains": "ORD-0002"}]},
  "response": {"status": 400, "headers": {"Content-Type": "application/json"},
               "jsonBody": {"errors": ["<downstream error message>"]}}}' | jq -r .id
curl -s -X DELETE localhost:<wiremock-port>/__admin/mappings/<id>
```

A 5xx stub usually triggers the app's retries (warnings) before the single failure alert.
