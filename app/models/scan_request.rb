# Pedido de varredura manual. O painel não tem permissão para enviar ARP, então só
# deixa um arquivo; o systemd (ip-checker-scan.path) o vê e roda a mesma tarefa do
# timer. Como é a mesma unidade, duas varreduras nunca rodam ao mesmo tempo.
module ScanRequest
  module_function

  def file = Rails.root.join(ENV.fetch("DATABASE_PATH", "storage/dev")).dirname.join("run-scan")

  def create = FileUtils.touch(file)
end
