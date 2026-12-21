# OpenapiClient::APIKeyRead

## Properties

| Name | Type | Description | Notes |
| ---- | ---- | ----------- | ----- |
| **organization_id** | **String** |  |  |
| **project_id** | **String** |  | [optional] |
| **environment_id** | **String** |  | [optional] |
| **object_type** | [**MemberAccessObj**](MemberAccessObj.md) |  | [optional] |
| **access_level** | [**MemberAccessLevel**](MemberAccessLevel.md) |  | [optional] |
| **owner_type** | [**APIKeyOwnerType**](APIKeyOwnerType.md) |  |  |
| **id** | **String** |  |  |
| **secret** | **String** |  | [optional] |
| **created_at** | **Time** |  |  |
| **created_by_member** | [**OrgMemberRead**](OrgMemberRead.md) |  | [optional] |
| **last_used_at** | **Time** |  | [optional] |

See [working with Ruby models](README.md#work-with-models) for construction and validation.
