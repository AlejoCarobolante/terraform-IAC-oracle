#!/bin/bash
# Script de primer arranque (cloud-init). Terraform lo procesa con templatefile():
# las variables entre llaves con $ vienen de variables.tf. Las del shell se escriben sin llaves ($VAR).
#
# Deja la VM lista para producción:
#   K3s (sin Traefik) + ingress-nginx + cert-manager (ClusterIssuer letsencrypt-prod) + ArgoCD
#
# Log completo: /var/log/user-data.log   (sudo tail -f /var/log/user-data.log)
exec > >(tee /var/log/user-data.log | logger -t user-data -s 2>/dev/console) 2>&1
set -euo pipefail
set -x

export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

# Reintenta un comando hasta que funcione (la API o los webhooks tardan en estar listos).
retry() {
  for i in $(seq 1 30); do
    "$@" && return 0
    echo "Reintentando ($i/30): $*"
    sleep 10
  done
  return 1
}

# --- Sistema ---
# Logs del sistema con tope, para que no llenen el disco.
mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=500M\n' > /etc/systemd/journald.conf.d/size.conf
systemctl restart systemd-journald

# --- K3s ---
# Sin Traefik: el ingress lo maneja ingress-nginx.
mkdir -p /etc/rancher/k3s
cat > /etc/rancher/k3s/config.yaml <<'EOF'
disable:
  - traefik
EOF
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="${k3s_version}" sh -

retry kubectl get nodes
kubectl wait --for=condition=Ready node --all --timeout=300s

# kubectl para el usuario ubuntu, sin sudo.
mkdir -p /home/ubuntu/.kube
cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
chown -R ubuntu:ubuntu /home/ubuntu/.kube
chmod 600 /home/ubuntu/.kube/config

# --- ingress-nginx ---
# Manifiesto "cloud": Service LoadBalancer, que K3s expone en los puertos 80/443 de la VM.
retry kubectl apply -f "https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-${ingress_nginx_version}/deploy/static/provider/cloud/deploy.yaml"
kubectl -n ingress-nginx wait --for=condition=Available deployment/ingress-nginx-controller --timeout=300s

# --- cert-manager ---
retry kubectl apply -f "https://github.com/cert-manager/cert-manager/releases/download/${cert_manager_version}/cert-manager.yaml"
kubectl -n cert-manager wait --for=condition=Available deployment --all --timeout=300s

# El webhook de cert-manager tarda unos segundos más en aceptar recursos: por eso el retry.
cat > /tmp/cluster-issuer.yaml <<'EOF'
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-prod
spec:
  acme:
    server: https://acme-v02.api.letsencrypt.org/directory
    email: ${acme_email}
    privateKeySecretRef:
      name: letsencrypt-prod-account-key
    solvers:
      - http01:
          ingress:
            ingressClassName: nginx
EOF
retry kubectl apply -f /tmp/cluster-issuer.yaml

# --- ArgoCD ---
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
# --server-side: los CRDs de ArgoCD son demasiado grandes para el apply normal.
retry kubectl apply -n argocd --server-side --force-conflicts -f "https://raw.githubusercontent.com/argoproj/argo-cd/${argocd_version}/manifests/install.yaml"
# El TLS lo termina ingress-nginx (con cert-manager), así que argocd-server sirve HTTP adentro del cluster.
kubectl -n argocd patch configmap argocd-cmd-params-cm --type merge -p '{"data":{"server.insecure":"true"}}'
kubectl -n argocd rollout restart deployment/argocd-server
kubectl -n argocd wait --for=condition=Available deployment --all --timeout=600s

echo "Listo. Contraseña inicial de admin de ArgoCD:"
echo "  sudo k3s kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
