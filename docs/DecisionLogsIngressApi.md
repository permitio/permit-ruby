# OpenapiClient::DecisionLogsIngressApi

Use a [configured test client](README.md#set-up-the-client) for these examples.

| Method | HTTP request | Description |
| ------ | ------------ | ----------- |
| [**insert_opa_decision_logs**](DecisionLogsIngressApi.md#insert_opa_decision_logs) | **POST** /v2/decision-logs/ingress | OPA Decision Logs Ingress |


## insert_opa_decision_logs

> insert_opa_decision_logs(request_body)

OPA Decision Logs Ingress

This ingress endpoint captures OPA decision logs.

### Examples

```ruby
require 'time'

api_instance = OpenapiClient::DecisionLogsIngressApi.new(permit.api.client)
request_body = [3.56] # Array<Object> | 

begin
  # OPA Decision Logs Ingress
  api_instance.insert_opa_decision_logs(request_body)
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

#### Using the insert_opa_decision_logs_with_http_info variant

This returns an Array which contains the response data (`nil` in this case), status code and headers.

> <Array(nil, Integer, Hash)> insert_opa_decision_logs_with_http_info(request_body)

```ruby
begin
  # OPA Decision Logs Ingress
  data, status_code, headers = api_instance.insert_opa_decision_logs_with_http_info(request_body)
  p status_code # => 2xx
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

### Parameters

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **request_body** | **Array&lt;Object&gt;** |  |  |

### Return type

nil (empty response body)

### Authorization

[Bearer token](README.md#set-up-the-client)

### HTTP request headers

- **Content-Type**: application/json
- **Accept**: application/json

