# 04. Ingress

**Goal:** open the application from your Mac over HTTP.

Request path: `curl` -> port 8080 -> Traefik -> Ingress -> Service -> Pod.

1. Create the resources.

```bash
kubectl apply -n lessons -f lessons/04-ingress/
kubectl rollout status -n lessons deployment/whoami
kubectl get ingress -n lessons
```

```text
NAME     CLASS     HOSTS              ADDRESS   PORTS   AGE
whoami   traefik   whoami.localhost             80      1s
```

2. Call the application from your Mac.

```bash
curl -s http://whoami.localhost:8080
```

```text
Hostname: whoami-6c865b4b9b-k87r6
Host: whoami.localhost:8080
X-Forwarded-For: 172.22.0.2
X-Forwarded-Host: whoami.localhost:8080
X-Forwarded-Server: traefik-756f894d6-gtrwg
```

Traefik added the `X-Forwarded-*` headers.

3. Check load balancing and an unknown host.

```bash
for i in 1 2 3 4 5 6; do curl -s http://whoami.localhost:8080 | grep Hostname; done
curl -s -o /dev/null -w '%{http_code}\n' http://other.localhost:8080
kubectl get pods -n traefik
```

```text
Hostname: whoami-6c865b4b9b-r7m5k
Hostname: whoami-6c865b4b9b-r7m5k
Hostname: whoami-6c865b4b9b-5frmc
Hostname: whoami-6c865b4b9b-r7m5k
Hostname: whoami-6c865b4b9b-k87r6
Hostname: whoami-6c865b4b9b-5frmc
404
NAME                      READY   STATUS    RESTARTS   AGE
traefik-756f894d6-gtrwg   1/1     Running   0          4m48s
traefik-756f894d6-kzsb9   1/1     Running   0          4m48s
```

**Question:** why does `other.localhost` return 404? Who sends that status code?

**Cleanup:** `kubectl delete -n lessons -f lessons/04-ingress/`
