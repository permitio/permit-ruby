# Ruby API reference

Most applications only need [the Permit client](../README.md). This directory describes the
lower-level API classes and models bundled with the SDK. Its tables reflect the checked-in
OpenAPI schema. Availability depends on your environment and API key scope.

## Set up the client

The API examples use the `permit` instance below. Each instance keeps its own credentials
and settings. Use a test environment and supply its key through the process environment.

```ruby
require 'permit'

permit = Permit.new(ENV.fetch('PERMIT_API_KEY'))
```

Replace example IDs and keys before trying a call. Create, update, assign and delete operations
change remote data. Choose either the regular method or its `_with_http_info` variant for a
single operation. Calling both would send two requests. The latter returns the data, HTTP
status and headers. Keep response bodies, headers and exception details out of logs.

## Work with models

The property tables give each attribute's Ruby type. Supply required values when creating a
request. Omit optional attributes you do not intend to change. For example, to construct and
validate a [user](UserCreate.md) locally, use the following code after the setup above.

```ruby
user = OpenapiClient::UserCreate.new(key: 'alex', first_name: 'Alex')
raise ArgumentError, 'Invalid user' unless user.valid?
```

Use `OpenapiClient::UserCreate.attribute_map` to inspect the mapping from Ruby attributes
to keys in the JSON payload. A read model describes what the service returns. Do not send
it in place of a create or update model.

## Reference by task

| Area | API classes |
| --- | --- |
| People | [Users](UsersApi.md), [user attributes](UserAttributesApi.md) |
| Tenancy | [Tenants](TenantsApi.md), [role assignments](RoleAssignmentsApi.md) |
| Roles | [Roles](RolesApi.md), [resource roles](ResourceRolesApi.md) |
| Resources | [Definitions](ResourcesApi.md), [instances](ResourceInstancesApi.md) |
| Resource schema | [Actions](ResourceActionsApi.md), [attributes](ResourceAttributesApi.md) |
| Policy | [Policy](PolicyApi.md), [repositories](PolicyGitRepositoriesApi.md) |
| Conditions | [Sets](ConditionSetsApi.md), [rules](ConditionSetRulesApi.md) |
| Decisions | [PDPs](PolicyDecisionPointsApi.md), [logs](DecisionLogsApi.md) |
| Logging | [Decision ingestion](DecisionLogsIngressApi.md), [audit logs](AuditLogsApi.md) |
| Elements | [Configuration](ElementsConfigsApi.md), [audit data](AuditElementsDataApi.md) |
| Elements users | [User data](UsersElementsDataApi.md), [login](AuthenticationApi.md) |
| Workspace | [Organizations](OrganizationsApi.md), [members](MembersApi.md) |
| Deployment | [Projects](ProjectsApi.md), [environments](EnvironmentsApi.md) |
| Credentials | [API keys](APIKeysApi.md) |
| Other API classes | [OPAL](OPALDataApi.md), [instructions](InstructionsApi.md) |
| Development | [Default endpoints](DefaultApi.md) |
