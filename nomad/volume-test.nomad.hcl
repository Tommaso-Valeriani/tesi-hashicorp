job "volume-test" {
  datacenters = ["dc1"]
  type        = "service"

  group "prova" {
    volume "dati" {
      type   = "host"
      source = "test-data"
    }

    task "scrivi" {
      driver = "docker"

      volume_mount {
        volume      = "dati"
        destination = "/data"
      }

      config {
        image   = "busybox:1.36"
        command = "sh"
        args    = ["-c", "date >> /data/log.txt; sleep 3600"]
      }

      resources {
        cpu    = 50
        memory = 32
      }
    }
  }
}
