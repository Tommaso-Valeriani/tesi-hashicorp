# Nomad Autoscaler: legge le metriche da Nomad (senza Prometheus)
# e cambia il numero di repliche dei gruppi che hanno un blocco "scaling".
#   nomad job run nomad/autoscaler.nomad.hcl

job "autoscaler" {
  datacenters = ["dc1"]
  type        = "service"

  group "autoscaler" {
    count = 1

    task "autoscaler" {
      driver = "docker"

      config {
        image   = "hashicorp/nomad-autoscaler:0.6.0"
        command = "nomad-autoscaler"
        args    = ["agent", "-config", "${NOMAD_TASK_DIR}/config.hcl"]
      }

      # L'indirizzo del server Nomad arriva da Consul, non è scritto a mano.
      template {
        destination = "local/config.hcl"
        data        = <<EOT
            nomad {
            address = "{{ range service "http.nomad" }}http://{{ .Address }}:{{ .Port }}{{ end }}"
            }

            apm "nomad-apm" {
            driver = "nomad-apm"
            }

            strategy "target-value" {
            driver = "target-value"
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
