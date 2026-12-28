def literal_env($name):
  [.env[] | select(.name == $name)]
  | if length == 1 and (.[0].value | type == "string") and .[0].valueFrom == null
    then .[0].value
    else error("Town requires one explicit \($name) value")
    end;

if length != 1 or .[0].apiVersion != "apps/v1" or .[0].kind != "Deployment"
then error("Supply one Town Deployment JSON document")
else .[0]
end
| [.spec.template.spec.containers[] | select(.name == "town")]
| if length != 1 then error("Deployment requires one town container") else .[0] end
| if literal_env("TOWN_AUTH_MODE") != "accounts" or (literal_env("TOWN_WORKSPACE_TENANT_ID") | length == 0)
  then error("Supply the opt-in account workspace configuration")
  else literal_env("PESTILENCE_URL")
  end
| if (contains("$(") | not) and test("\\Ahttps://[^/?#\\\\[:space:]@]+([/?#][^\\\\[:space:]]*)?\\z"; "i")
  then true
  else error("Account workspaces require an explicit HTTPS PESTILENCE_URL")
  end
