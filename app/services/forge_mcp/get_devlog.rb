module ForgeMcp
  class GetDevlog < BaseTool
    description "Get one devlog entry with its full markdown content."
    annotations(read_only_hint: true, destructive_hint: false, open_world_hint: false)
    input_schema(
      properties: { devlog_id: { type: "integer" } },
      required: [ "devlog_id" ],
      additionalProperties: false
    )

    def perform(devlog_id:)
      devlog = Devlog.find(devlog_id)
      authorize devlog, :show?

      serialize_devlog(devlog).merge(content: devlog.content)
    end
  end
end
