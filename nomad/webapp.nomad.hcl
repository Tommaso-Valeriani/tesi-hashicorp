# App "lista della spesa": database MySQL + PHP/Apache.
# Da lanciare dalla radice del repository (i percorsi di file() partono da lì):
#   nomad job run -var="immagine=UTENTE/lista-spesa:1.0" nomad/webapp.nomad.hcl
#
# Il nome del job deve restare "webapp": la policy di Vault permette di leggere
# solo i segreti sotto secret/default/<nome del job>/.

variable "immagine" {
  type        = string
  description = "Immagine dell'app su Docker Hub, es. utente/lista-spesa:1.0"
}

job "webapp" {
  datacenters = ["dc1"]
  type        = "service"

  # ---------------------------------------------------------------- database
  group "db" {
    count = 1
    shutdown_delay = "5s"

    # Host volume dichiarato sul client, Nomad alloca il gruppo dove esiste.
    volume "dati" {
      type   = "host"
      source = "mysql-data"
    }

    network {
      port "db" {
        to = 3306
      }
    }

    service {
      name = "mysql"
      port = "db"

      check {
        type     = "tcp"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "mysql" {
      driver = "docker"

      # Il task si autentica a Vault con la propria identità Nomad.
      vault {}

      volume_mount {
        volume      = "dati"
        destination = "/var/lib/mysql"
      }

      config {
        image   = "mysql:8.4"
        ports   = ["db"]
        # Gli script di questa cartella girano solo al primo avvio (volume vuoto).
        volumes = ["local/initdb:/docker-entrypoint-initdb.d"]
        args    = ["--max-connections=500"]
      }

      env {
        MYSQL_DATABASE = "lista_spesa"
        MYSQL_USER     = "app"
      }

      template {
        destination = "secrets/db.env"
        env         = true
        data        = <<EOT
        {{ with secret "secret/data/default/webapp/db" }}
          MYSQL_PASSWORD={{ .Data.data.password | toJSON }}
          MYSQL_ROOT_PASSWORD={{ .Data.data.root_password | toJSON }}
        {{ end }}
        EOT
      }

      template {
        destination = "local/initdb/01-schema.sql"
        data        = file("app/sql/01-schema.sql")
      }

      template {
        destination = "local/initdb/02-popola.sql"
        data        = file("app/sql/02-popola.sql")
      }

      template {
        destination = "local/initdb/03-sessioni.sql"
        data        = file("app/sql/03-sessioni.sql")
      }

      resources {
        cpu    = 500
        memory = 1024
      }
    }
  }

  # ---------------------------------------------------------------- web
  group "web" {
    # Due repliche: le sessioni PHP ora sono salvate sul database.
    count = 2
    shutdown_delay = "5s"

    # Evitiamo che una replica di web finisca nel client 1, che ospita solo il db.
    constraint {
      attribute = "${attr.unique.hostname}"
      operator  = "!="
      value     = "nomad-client-1"
    }

    # Distribuisce le repliche tra i client disponibili.
    spread {
      attribute = "${node.unique.name}"
    }

    scaling {
      enabled = true
      min     = 2
      max     = 6

      policy {
        evaluation_interval = "10s"
        cooldown            = "1m"

        check "cpu" {
          source = "nomad-apm"
          query  = "avg_cpu-allocated"

          strategy "target-value" {
            target = 70
          }
        }
      }
    }

    network {
      port "http" {
        to     = 80
      }
    }

    service {
      name = "webapp"
      port = "http"

      # login.php si collega al DB: se il DB non risponde, il check fallisce.
      check {
        type     = "http"
        path     = "/login.php"
        interval = "10s"
        timeout  = "2s"

        # Riavvia la replica dopo tre controlli falliti consecutivi.
        check_restart {
          limit = 3
          grace = "30s"
        }
      }
    }

    task "php" {
      driver = "docker"

      vault {}

      config {
        image = var.immagine
        ports = ["http"]
      }

      # Valori non segreti, con i nomi letti da database.php
      env {
        DB_NAME = "lista_spesa"
        DB_USER = "app"
      }

      # Indirizzo del DB da Consul
      template {
        destination = "local/db-host.env"
        env         = true
        data        = <<EOT
        {{ range service "mysql|any" }}
          DB_HOST={{ .Address }}
          DB_PORT={{ .Port }}
        {{ end }}
        EOT
      }

      # Password da Vault
      template {
        destination = "secrets/db.env"
        env         = true
        data        = <<EOT
        {{ with secret "secret/data/default/webapp/db" }}
          DB_PASSWORD={{ .Data.data.password | toJSON }}
        {{ end }}
        EOT
      }

      resources {
        cpu    = 500
        memory = 256
      }
    }
  }
}
