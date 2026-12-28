# Fotografia da rede separada por situação. A tela e os e-mails usam a mesma conta.
class Findings
  attr_reader :all

  def initialize = @all = IpAddress.whole_network

  def unregistered = with(:unregistered)
  def conflicts = with(:conflict)
  def unclassified = with(:unclassified)
  def personal = with(:personal)
  def free = with(:free)
  def registered = all.select(&:registered?)

  # Nada esperando uma ação de alguém
  def none? = unregistered.empty? && conflicts.empty? && unclassified.empty?

  private

  def with(status) = all.select { |ip| ip.status == status }
end
