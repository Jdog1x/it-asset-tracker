# Private registry for the API image. CI pushes one tag per commit (the git SHA).

resource "aws_ecr_repository" "app" {
  name = var.project_name # "it-asset-tracker"

  # A SHA tag always means the same image, which makes rollbacks trustworthy
  image_tag_mutability = "IMMUTABLE"

  # Let `terraform destroy` remove the repo even when it still holds images
  force_delete = true

  image_scanning_configuration {
    scan_on_push = true # basic vulnerability scanning, free
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# Keep the 10 newest images (plenty of rollback targets), delete the rest to save storage
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the 10 most recent images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
