# ЛР‑5. GitOps з Argo CD

Гілка `codex/devops-lab5-gitops` містить кореневий Application у `bootstrap/`, дочірній Application у `argocd-apps/` та Helm-чарт з ЛР‑4 у `charts/galactic-auction/`. Чарт створює PostgreSQL і запускає Alembic перед розгортанням API. Паролі PostgreSQL і ключ JWT генеруються в окремому namespace під час синхронізації та зберігаються в Kubernetes Secret. При повторній синхронізації Secret зберігає свої значення.

## Перший реліз

GitHub Actions збирає, сканує Trivy та публікує образ у `ghcr.io/boler226/galactic-auction` після push тегу `gitops-v*`. Ім’я тегу вбудовується в образ і повертається через `/version`. Для першого розгортання перевір, що пакет містить тег `gitops-v1.0.0` і доступний для читання з minikube. Для приватного пакета створи в `galactic-auction-gitops` registry Secret із правом читання та задай його ім’я в `imagePullSecrets` у `values-minikube.yaml`.

## Встановлення Argo CD

Команди для PowerShell із кореня репозиторію. Потрібні Docker, minikube, `kubectl` і [`argocd`](https://github.com/argoproj/argo-cd/releases/tag/v3.6.4) у `PATH`.

```powershell
minikube start -p galactic-auction-gitops --driver=docker --cpus=4 --memory=4096
kubectl --context galactic-auction-gitops create namespace argocd
kubectl --context galactic-auction-gitops -n argocd apply --server-side -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.4/manifests/install.yaml
kubectl --context galactic-auction-gitops -n argocd rollout status deploy/argocd-server --timeout=300s
argocd admin initial-password -n argocd --kube-context galactic-auction-gitops
kubectl --context galactic-auction-gitops -n argocd port-forward svc/argocd-server 8080:443
```

В окремому терміналі виконай `argocd login localhost:8080 --username admin --insecure` і введи початковий пароль. Зміни його командою `argocd account update-password` і відкрий [інтерфейс Argo CD](https://localhost:8080). Репозиторій застосунку публічний.

Застосуй тільки кореневий Application. Він створить дочірній `auction`, який розгорне чарт.

```powershell
kubectl --context galactic-auction-gitops apply -f bootstrap/root.yaml
argocd app wait auction --sync --health --timeout 300
kubectl --context galactic-auction-gitops -n galactic-auction-gitops port-forward svc/auction-galactic-auction-app 8081:80
```

На захисті відкрий дерево `auction` в Argo CD та перевір `Invoke-RestMethod http://localhost:8081/version` в окремому терміналі. Після заміни Pod перезапусти `port-forward`, якщо його сесія завершилась.

## Реліз, дрейф і відкат

1. Створи новий Git-тег `gitops-v1.1.0` на коміті релізу й запуш його. Дочекайся появи образу в GHCR. Зміни тільки `image.tag` у `values-minikube.yaml`, виконай commit і push у гілку ЛР‑5. Дочекайся автоматичної синхронізації та перевір новий тег через `/version`. При зміні схеми БД також онови `migrations.imageTag` до образу з відповідними міграціями.
2. Поки `selfHeal: false`, виконай `kubectl --context galactic-auction-gitops -n galactic-auction-gitops scale deployment/auction-galactic-auction-app --replicas=3`. В Argo CD має з’явитися `OutOfSync`. Зміни `selfHeal` на `true` в `argocd-apps/auction.yaml`, зроби commit і push. Після синхронізації дочірнього Application перевір, що реплік знову дві. Повтори ручне масштабування й покажи автоматичне відновлення.
3. Зміни тільки `image.tag` у `values-minikube.yaml` на `gitops-tag-does-not-exist`, зроби окремий commit і push. Після застосування Deployment статус синхронізації має стати `Synced`. Новий Pod отримає `ErrImagePull` або `ImagePullBackOff`, а приблизно через 90 секунд без прогресу Deployment має перейти в `Degraded`. Старі Pod залишаються доступними під час невдалого rolling update.
4. Виконай `git revert <SHA-коміту-з-неіснуючим-тегом>` і `git push`. Покажи відновлені `Synced / Healthy`, відповідь `/version`, `git log --oneline` і `argocd app history auction`.

Документація Argo CD: [встановлення](https://argo-cd.readthedocs.io/en/stable/getting_started/), [App of Apps](https://argo-cd.readthedocs.io/en/stable/operator-manual/cluster-bootstrapping/), [автоматична синхронізація](https://argo-cd.readthedocs.io/en/stable/user-guide/auto_sync/).
