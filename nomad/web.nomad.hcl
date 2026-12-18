job "web" {
  datacenters = ["dc1"]
  type        = "service"

  group "web" {
    count = 2

    constraint {
      distinct_hosts = true
    }

    network {
      port "http" {
        to = 80
      }
    }

    service {
      name = "web"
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
        image = "nginx:1.27"
        ports = ["http"]
      }

      resources {
        cpu    = 100
        memory = 64
      }
    }
  }
}
