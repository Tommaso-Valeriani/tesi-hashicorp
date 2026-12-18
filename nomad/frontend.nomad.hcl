job "frontend" {
  datacenters = ["dc1"]
  type        = "service"

  group "frontend" {
    count          = 2
    shutdown_delay = "5s"

    constraint {
      distinct_hosts = true
    }

    network {
      port "http" {
        static = 8080
        to     = 80
      }
    }

    service {
      name = "frontend"
      port = "http"

      check {
        type     = "http"
        path     = "/"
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

        upstream api {
          {{ range service "api" }}  server {{ .Address }}:{{ .Port }};
          {{ else }}  server 127.0.0.1:65535;
          {{ end }}}

        server {
          listen 80;
          location / {
            proxy_pass http://api;
          }
        }
      EOT
      }

      resources {
        cpu    = 100
        memory = 128
      }
    }
  }
}
