# OpenapiClient::Actor

## Class instance methods

### `openapi_one_of`

Returns the list of classes defined in oneOf.

#### Example

```ruby
require 'openapi_client'

OpenapiClient::Actor.openapi_one_of
# =>
# [
#   :'AuthnMeAPIKeyRead',
#   :'AuthnMeMemberRead',
#   :'AuthnMeUserRead'
# ]
```

### `openapi_discriminator_name`

Returns the discriminator's property name.

#### Example

```ruby
require 'openapi_client'

OpenapiClient::Actor.openapi_discriminator_name
# => :'actor_type'
```

### `openapi_discriminator_mapping`

Returns the discriminator's mapping.

#### Example

```ruby
require 'openapi_client'

OpenapiClient::Actor.openapi_discriminator_mapping
# =>
# {
#   :'api_key' => :'AuthnMeAPIKeyRead',
#   :'member' => :'AuthnMeMemberRead',
#   :'user' => :'AuthnMeUserRead'
# }
```

### build

Build the matching model from the `actor_type` field.

#### Example

```ruby
require 'openapi_client'

OpenapiClient::Actor.build(actor_type: 'api_key').class
# => OpenapiClient::AuthnMeAPIKeyRead

OpenapiClient::Actor.build(actor_type: 'unknown')
# => nil
```

#### Parameters

| Name | Type | Description |
| ---- | ---- | ----------- |
| **data** | **Mixed** | data to be matched against the list of oneOf items |

#### Return type

- `AuthnMeAPIKeyRead`
- `AuthnMeMemberRead`
- `AuthnMeUserRead`
- `nil` (if no type matches)

