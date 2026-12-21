# OpenapiClient::PolicyApi

Use a [configured test client](README.md#set-up-the-client) for these examples.

| Method | HTTP request | Description |
| ------ | ------------ | ----------- |
| [**get_opal_data_sources**](PolicyApi.md#get_opal_data_sources) | **GET** /v2/opal/data/config | Get Opal Data Sources |
| [**get_opal_data_sources_opal_data_config_get**](PolicyApi.md#get_opal_data_sources_opal_data_config_get) | **GET** /opal/data/config | Get Opal Data Sources |


## get_opal_data_sources

> <DataSourceConfig> get_opal_data_sources(opts)

Get Opal Data Sources

### Examples

```ruby
require 'time'

api_instance = OpenapiClient::PolicyApi.new(permit.api.client)
opts = {
  token: 'token_example' # String | 
}

begin
  # Get Opal Data Sources
  result = api_instance.get_opal_data_sources(opts)
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

#### Using the get_opal_data_sources_with_http_info variant

This returns an Array which contains the response data, status code and headers.

> <Array(<DataSourceConfig>, Integer, Hash)> get_opal_data_sources_with_http_info(opts)

```ruby
begin
  # Get Opal Data Sources
  data, status_code, headers = api_instance.get_opal_data_sources_with_http_info(opts)
  p status_code # => 2xx
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

### Parameters

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **token** | **String** |  | [optional] |

### Return type

[**DataSourceConfig**](DataSourceConfig.md)

### Authorization

No authorization required

### HTTP request headers

- **Content-Type**: Not defined
- **Accept**: application/json


## get_opal_data_sources_opal_data_config_get

> <DataSourceConfig> get_opal_data_sources_opal_data_config_get(opts)

Get Opal Data Sources

### Examples

```ruby
require 'time'

api_instance = OpenapiClient::PolicyApi.new(permit.api.client)
opts = {
  token: 'token_example' # String | 
}

begin
  # Get Opal Data Sources
  result = api_instance.get_opal_data_sources_opal_data_config_get(opts)
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

#### Using the get_opal_data_sources_opal_data_config_get_with_http_info variant

This returns an Array which contains the response data, status code and headers.

> <Array(<DataSourceConfig>, Integer, Hash)> get_opal_data_sources_opal_data_config_get_with_http_info(opts)

```ruby
begin
  # Get Opal Data Sources
  data, status_code, headers = api_instance.get_opal_data_sources_opal_data_config_get_with_http_info(opts)
  p status_code # => 2xx
rescue OpenapiClient::ApiError => e
  warn "Permit API returned HTTP #{e.code}"
end
```

### Parameters

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **token** | **String** |  | [optional] |

### Return type

[**DataSourceConfig**](DataSourceConfig.md)

### Authorization

No authorization required

### HTTP request headers

- **Content-Type**: Not defined
- **Accept**: application/json

