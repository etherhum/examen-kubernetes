resource "helm_release" "ingress_nginx" {
  name       = "ingress-nginx"
  namespace  = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  version    = var.chart_versions.ingress_nginx

  # Helm attendrait l'adresse du LoadBalancer, qui n'existe qu'avec `minikube tunnel`
  wait = false

  values = [file("${local.manifests}/ingress/values.yaml")]

  depends_on = [kubectl_manifest.namespace]
}
