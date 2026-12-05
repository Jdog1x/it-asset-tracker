# The one command CI (or an operator) can run on the instance: deploy a given image tag.
# A custom document with a strict parameter pattern means the deploy role can't run
# arbitrary shell commands, unlike AWS-RunShellScript.

resource "aws_ssm_document" "deploy" {
  name            = "${local.name}-deploy"
  document_type   = "Command"
  document_format = "JSON"

  content = jsonencode({
    schemaVersion = "2.2"
    description   = "Deploy an it-asset-tracker image (by git SHA) and verify /health/db; rolls back on failure"
    parameters = {
      imageTag = {
        type           = "String"
        description    = "Git commit SHA the image is tagged with"
        allowedPattern = "^[0-9a-f]{7,40}$"
      }
    }
    mainSteps = [{
      action = "aws:runShellScript"
      name   = "deploy"
      inputs = {
        timeoutSeconds = "600"
        runCommand     = ["/usr/local/bin/deploy-app.sh {{ imageTag }}"]
      }
    }]
  })
}
