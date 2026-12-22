# frozen_string_literal: true

class McpTokenPolicy < ApplicationPolicy
  def create?
    user&.staff?
  end

  def destroy?
    owner?
  end
end
