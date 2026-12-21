# Reads back what a rendered form submits for a multiple file field when no new
# file is chosen, so tests post the same values the browser does.
module AttachmentFormTestHelper
  def submitted_attachment_values(name)
    css_select("input[name='#{name}']").reject { |input| input["type"] == "file" }.map { |input| input["value"] }
  end
end

ActiveSupport.on_load(:action_dispatch_integration_test) do
  include AttachmentFormTestHelper
end
