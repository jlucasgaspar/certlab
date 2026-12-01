# The stage environment. Later issues add workload modules here (API, web).

module "github_oidc" {
  source = "../../modules/github-oidc"

  role_name         = "stage-certlab-ci-deploy"
  github_subject    = "repo:jlucasgaspar/certlab:environment:stage"
  state_bucket_name = var.state_bucket_name
  state_key         = "envs/stage/terraform.tfstate"
}
