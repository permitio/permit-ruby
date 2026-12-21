# OpenapiClient::DetailedAuditLog

## Properties

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **id** | **String** |  |  |
| **raw_data** | [**RawData**](RawData.md) |  |  |
| **input** | **Object** |  | [optional] |
| **result** | **Object** |  | [optional] |
| **context** | **Object** |  | [optional] |
| **action** | **String** |  |  |
| **timestamp** | **Time** |  |  |
| **query** | **String** |  |  |
| **user_key** | **String** |  | [optional] |
| **user_email** | **String** |  | [optional] |
| **user_name** | **String** |  | [optional] |
| **resource_type** | **String** |  | [optional] |
| **tenant** | **String** |  | [optional] |
| **decision** | **Boolean** |  | [optional] |
| **reason** | **String** |  | [optional] |
| **pdp_config_id** | **String** |  |  |
| **env_id** | **String** |  |  |
| **project_id** | **String** |  |  |
| **org_id** | **String** |  |  |
| **objects** | [**AuditLogObjects**](AuditLogObjects.md) |  |  |

See [working with Ruby models](README.md#work-with-models) for construction and validation.
