job "api" {
  datacenters = ["dc1"]
  type        = "service"

  group "api" {
    count          = 2
    shutdown_delay = "5s"

    network {
      port "http" {
        to = 8080
      }
    }

    service {
      name = "api"
      port = "http"

      check {
        type     = "http"
        path     = "/"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "echo" {
      driver = "docker"

      config {
        image = "hashicorp/http-echo:1.0"
        ports = ["http"]
        args  = [
          "-listen", ":8080",
          "-text", "api: risposta dall'istanza ${NOMAD_SHORT_ALLOC_ID} su ${NOMAD_IP_http}",
        ]
      }

      resources {
        cpu    = 50
        memory = 32
      }
    }
  }
}
