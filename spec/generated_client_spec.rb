# frozen_string_literal: true

# Keep the generated client and model constructor checks in a single inventory.
RSpec.describe OpenapiClient do
  %w[
    APIKeysApi AuditElementsDataApi AuditLogsApi AuthenticationApi ConditionSetRulesApi
    ConditionSetsApi DecisionLogsApi DecisionLogsIngressApi DefaultApi ElementsConfigsApi
    EnvironmentsApi InstructionsApi MembersApi OPALDataApi OrganizationsApi PolicyApi
    PolicyDecisionPointsApi PolicyGitRepositoriesApi ProjectsApi ResourceActionsApi
    ResourceAttributesApi ResourceInstancesApi ResourceRolesApi ResourcesApi RoleAssignmentsApi
    RolesApi TenantsApi UserAttributesApi UsersApi UsersElementsDataApi ActionBlockEditable
    ActionBlockRead ActionObject AddRolePermissions APIKeyCreate APIKeyOwnerType APIKeyRead
    APIKeyScopeRead AttributeBlockEditable AttributeBlockRead AttributeType Attributes
    AuditLogObjects AuditLog AuthnMeAPIKeyRead AuthnMeMemberRead AuthnMeRead AuthnMeUserRead
    ConditionSetCreate ConditionSetRead ConditionSetRuleCreate ConditionSetRuleRead
    ConditionSetRuleRemove ConditionSetType ConditionSetUpdate DataSourceConfig DataSourceEntry
    DetailedAuditLog DevLogin DummyEngineModel ElementsConfigCreate ElementsConfigRead
    ElementsConfigRuntimeRead ElementsConfigUpdate ElementsEnvTypeRead ElementsEnvTypeUpdate
    ElementsPermissionLevel ElementsRoleRead ElementsType ElementsUserCreate
    ElementsUserRoleCreate ElementsUserRoleRemove EmbeddedLoginRequestOutput Engine
    EnvironmentCreate EnvironmentObject EnvironmentRead EnvironmentStats EnvironmentUpdate
    FailedInvite FullData HTTPValidationError IdentityRead InviteAttemptResult InviteCreate
    InviteRead InviteStatus Labels LanguageInstructions LocationInner LoginResult
    MemberAccessLevel MemberAccessObj MultiInviteResult OnboardingStep OPADecisionLog
    OPAEngineDecisionLog OPALabels OPAMetrics OPALClient OrgMemberRead OrgMemberUpdate
    OrganizationCreate OrganizationObject OrganizationRead OrganizationReadWithAPIKey
    OrganizationUpdate PaginatedResultAPIKeyRead PaginatedResultAuditLog
    PaginatedResultElementsConfigRead PaginatedResultOPADecisionLog PaginatedResultUserRead
    PdpConfigObject PDPConfigRead PDPContext Pdp PDPState PDPStateUpdate PdpValues
    PermissionLevelRoleRead PolicyRepoCreate PolicyRepoRead PolicyRepoStatus ProgrammingLanguage
    ProjectCreate ProjectObject ProjectRead ProjectUpdate RawData RelationshipTupleObject
    RemoteConfig RemoveRolePermissions ResourceActionCreate ResourceActionRead
    ResourceActionUpdate ResourceAttributeCreate ResourceAttributeRead ResourceAttributeUpdate
    ResourceAttributes ResourceCreate ResourceId ResourceInstanceCreate ResourceInstanceRead
    ResourceInstanceUpdate ResourceRead ResourceReplace ResourceRoleCreate ResourceRoleRead
    ResourceRoleUpdate ResourceTypeObject ResourceUpdate RoleAssignmentCreate RoleAssignmentRead
    RoleAssignmentRemove RoleBlock RoleCreate RoleData RoleRead RoleUpdate Settings SSHAuthData
    Statistics TenantCreate TenantObject TenantRead TenantUpdate UserCreate UserData
    UserLoginRequestInput UserObject UserRead UserRoleCreate UserRoleRemove UserRole UserUpdate
    ValidationError WebhookCreate WebhookRead WebhookUpdate
  ].each do |name|
    it "loads and constructs #{name}" do
      klass = described_class.const_get(name, false)
      expect(klass.new).to be_instance_of(klass)
    end
  end
end

RSpec.describe OpenapiClient::Actor do
  it 'maps every supported actor to its concrete model' do
    mapping = described_class.openapi_discriminator_mapping
    kinds = described_class.openapi_one_of
    discriminator = described_class.openapi_discriminator_name
    expect(kinds).not_to be_empty
    expect(discriminator).not_to be_empty
    expect(mapping.values.sort).to eq(kinds.sort)
    mapping.each do |kind, model|
      actor = described_class.build(discriminator => kind.to_s)
      expect(actor).to be_instance_of(OpenapiClient.const_get(model, false))
    end
  end
end
