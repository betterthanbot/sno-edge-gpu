# Using the cluster

For a cluster that is installed and reachable from your laptop. To connect, see
[step 7 of the install guide](INSTALL.md#7-connect-your-laptop).

## Access

| What | How |
|---|---|
| Console | <https://console-openshift-console.apps.sno.edge.lab>, user `kubeadmin`, password in `out/kubeadmin-password` |
| `oc` | `export KUBECONFIG=<path to out>/kubeconfig` |
| SSH | `ssh core@192.168.50.10`, with the SSH key used for the build |
| Status summary | `make status`, on the computer that built the ISO |

## Services

Each service runs as one small instance. Kafka, PostgreSQL and Redis store their data on `lvms-vg1`, the default storage class.

| Service | Address inside the cluster | Credentials |
|---|---|---|
| Kafka | `kafka-kafka-bootstrap.kafka.svc:9092` | None on port 9092 |
| PostgreSQL | `postgres-rw.postgres.svc:5432`, database `app` | `oc -n postgres get secret postgres-app -o yaml` (base64) |
| Redis | `redis.redis.svc:6379` | `REDIS_PASSWORD` in `site.mk` |
| NGINX | Node ports 30080 (HTTP) and 30443 (HTTPS) | |

- To put an application behind NGINX, create an Ingress with `ingressClassName: nginx`. Ports 80 and 443 belong to
  OpenShift's own router.
- Images for your own applications must be listed under `additionalImages` in `templates/appliance-config.yaml` before
  the build. The node can't pull anything else.

## GPU

The driver compiles after the install, which can take 10 to 20 minutes. Secure Boot must be off because the driver module
is unsigned.

```sh
oc -n nvidia-gpu-operator get ds          # find the driver daemonset; its name has an OS suffix
oc -n nvidia-gpu-operator exec ds/<driver daemonset> -c nvidia-driver-ctr -- nvidia-smi
```

## DNS and time

- **DNS:** the node resolves `api`, `api-int` and `*.apps` to its own IP with dnsmasq. Laptops use the line from
  `out/hosts`. Each additional application route needs its own entry there.
- **Time:** there is no NTP server, so the node uses its hardware clock. Set it to UTC before installing. Certificates are
  created on the build computer and are rejected if the node's clock is behind it.

## Debugging an install

On the node, as user `core`:

```sh
# While running from the ISO
sudo journalctl -fu sno-config -u 'load-config-iso@*' -u start-local-registry -u assisted-service

# After the restart
sudo journalctl -fu apply-operator-crs
```
