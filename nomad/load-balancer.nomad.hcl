# Load balancer: un Nginx su ogni client, porta 80.
# L'elenco delle repliche di "webapp" arriva da Consul.
#   nomad job run nomad/lb.nomad.hcl

job "load-balancer" {
  datacenters = ["dc1"]
  type        = "system" # una copia su ogni client

  group "nginx" {
    shutdown_delay = "5s"

    network {
      port "http" {
        static = 80
        to     = 80
      }
    }

    service {
      name = "load-balancer"
      port = "http"

      check {
        type     = "http"
        path     = "/load-balancer-health"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "nginx" {
      driver = "docker"

      config {
        image   = "nginx:1.27"
        ports   = ["http"]
        volumes = ["local:/etc/nginx/conf.d"]
      }

      template {
        destination   = "local/default.conf"
        change_mode   = "signal"
        change_signal = "SIGHUP"
        data          = <<EOT
        upstream webapp {
        {{ range service "webapp" }}  server {{ .Address }}:{{ .Port }};
        {{ else }}  server 127.0.0.1:65535; # nessuna replica: risponde 502
        {{ end }}}

        server {
          listen 80;

          location = /load-balancer-health {
            return 200 "ok\n";
          }

          location / {
            proxy_pass http://webapp;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            add_header X-Backend $upstream_addr; # solo per le prove
          }
        }
        EOT
      }

      resources {
        cpu    = 100
        memory = 64
      }
    }
  }
}
