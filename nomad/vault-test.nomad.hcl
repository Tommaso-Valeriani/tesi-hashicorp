job "vault-test" {
  group "prova" {
    task "leggi" {
      driver = "docker"
      vault {}

      template {
        destination = "secrets/test.env"
        data        = <<EOT
        {{ with secret "secret/data/default/vault-test/config" }}MESSAGGIO={{ .Data.data.messaggio }}{{ end }}
        EOT
      }

      config {
        image   = "busybox:1.36"
        command = "sleep"
        args    = ["3600"]
      }
    }
  }
}
