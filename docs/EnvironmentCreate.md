# OpenapiClient::EnvironmentCreate

## Properties

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **key** | **String** | A URL-friendly name of the environment (i.e: slug). You will be able to query later using this key instead of the id (UUID) of the environment. |  |
| **name** | **String** | The name of the environment |  |
| **description** | **String** | an optional longer description of the environment | [optional] |
| **custom_branch_name** | **String** | when using gitops feature, an optional branch name for the environment | [optional] |

See [working with Ruby models](README.md#work-with-models) for construction and validation.
