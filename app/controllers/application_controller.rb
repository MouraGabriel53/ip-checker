class ApplicationController < ActionController::Base
  helper_method :filters

  private

  # Filtros atuais com alguma troca, para uma ação ou um filtro não desfazer o outro.
  def filters(changes = {}) = params.permit(:view, :tag, :q).to_h.symbolize_keys.merge(changes).compact_blank
end
