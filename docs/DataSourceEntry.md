# OpenapiClient::DataSourceEntry

## Properties

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **url** | **String** | Url source to query for data |  |
| **config** | **Object** | Suggested fetcher configuration (e.g. auth or method) to fetch data with | [optional] |
| **topics** | **Array&lt;String&gt;** | topics the data applies to | [optional] |
| **dst_path** | **String** | OPA data api path to store the document at | [optional][default to &#39;&#39;] |
| **save_method** | **String** | Method used to write into OPA - PUT/PATCH | [optional][default to &#39;PUT&#39;] |

See [working with Ruby models](README.md#work-with-models) for construction and validation.
