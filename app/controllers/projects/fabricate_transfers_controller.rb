class Projects::FabricateTransfersController < ApplicationController
  def create
    project = Project.find(params[:project_id])
    authorize project, :transfer_to_fabricate?

    transfer = project.with_lock do
      stage = project.fabricate_transfer_stage
      project.create_fabricate_transfer!(user: current_user, stage: stage) if stage
    end
    return redirect_to project_path(project), alert: "This project can't move to Fabricate right now." unless transfer

    audit!("project.moved_to_fabricate", target: project, metadata: { stage: transfer.stage })
    redirect_to transfer.fabricate_url, allow_other_host: true
  end
end
