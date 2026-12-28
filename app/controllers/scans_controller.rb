class ScansController < ApplicationController
  # O painel consulta até aparecer uma varredura posterior ao pedido.
  def show = render json: { done: Scan.maximum(:id).to_i > params[:after].to_i }

  def create
    ScanRequest.create
    redirect_to root_path(filters.merge(waiting: Scan.maximum(:id).to_i))
  end
end
