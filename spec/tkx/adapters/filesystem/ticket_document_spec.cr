require "../../../spec_helper"

describe Tkx::Adapters::Filesystem::TicketDocument do
  describe "#to_model" do
    it "extracts id/status/priority/assignee/parent from frontmatter lines" do
      content = <<-CONTENT
        ---
        id: abc-1234
        status: in_progress
        deps: []
        links: []
        created: 2024-01-01T00:00:00Z
        type: task
        priority: 1
        assignee: Jane Doe
        parent: parent-001
        ---
        # A title

        Body
        CONTENT

      ticket = Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
      ticket.id.should eq("abc-1234")
      ticket.status.should eq("in_progress")
      ticket.priority.should eq("1")
      ticket.assignee.should eq("Jane Doe")
      ticket.parent.should eq("parent-001")
      ticket.type.should eq("task")
      ticket.created.should eq("2024-01-01T00:00:00Z")
    end

    it "normalizes a legacy 'done' status to 'closed'" do
      content = "---\nid: abc-1234\nstatus: done\n---\n# Title\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.status.should eq("closed")
    end

    it "defaults type to an empty string when absent" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# Title\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.type.should eq("")
    end

    it "extracts deps/links/tags as arrays" do
      content = <<-CONTENT
        ---
        id: abc-1234
        status: open
        deps: [a, b]
        links: [c]
        tags: [ui, backend]
        ---
        # Title
        CONTENT

      ticket = Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
      ticket.deps.should eq(["a", "b"])
      ticket.links.should eq(["c"])
      ticket.tags.should eq(["ui", "backend"])
    end

    it "defaults deps/links/tags/parent when absent" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# Title\n"
      ticket = Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
      ticket.deps.should eq([] of String)
      ticket.links.should eq([] of String)
      ticket.tags.should eq([] of String)
      ticket.parent.should be_nil
    end

    it "#body spans every section except '## Notes'" do
      content = <<-CONTENT
        ---
        id: abc-1234
        status: open
        ---
        # Title

        Intro

        ## Context

        More detail

        ## Notes

        **2024-01-01T00:00:00Z**

        A note
        CONTENT

      ticket = Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
      ticket.body.should eq("Intro\n\n## Context\n\nMore detail")
    end

    it "takes the title from the first '# ' line after the closing '---'" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# The Real Title\n\nBody\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.title.should eq("The Real Title")
    end

    it "ignores '## ' (two hashes) headings when looking for the title" do
      content = "---\nid: abc-1234\nstatus: open\n---\n## Not The Title\n# The Real Title\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.title.should eq("The Real Title")
    end

    it "ignores '# '-looking lines that appear before the frontmatter closes" do
      content = "---\nid: abc-1234\nstatus: open\n# not-a-title-field: value\n---\n# The Real Title\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.title.should eq("The Real Title")
    end

    it "keeps only the first matching title line" do
      content = "---\nid: abc-1234\nstatus: open\n---\n# First Title\n# Second Title\n"
      Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model.title.should eq("First Title")
    end

    it "carries every raw frontmatter field forward, known or not" do
      content = "---\nid: abc-1234\nstatus: open\ncustom-field: hello\n---\n# Title\n"
      ticket = Tkx::Adapters::Filesystem::TicketDocument.new(content).to_model
      ticket.raw_fields["custom-field"].should eq("hello")
    end
  end

  describe "#apply" do
    it "round-trips a status change without disturbing other fields" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\n---\n# Title\n\nBody\n"
      document = Tkx::Adapters::Filesystem::TicketDocument.new(content)
      ticket = document.to_model
      ticket.status = "closed"

      updated = document.apply(ticket)
      updated.should contain("status: closed")
      updated.should contain("# Title")
      updated.should contain("Body")
    end

    it "does not introduce empty assignee/tags/parent/external-ref lines that were never present" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\nlinks: []\npriority: 2\ntype: task\n---\n# Title\n\nBody\n"
      document = Tkx::Adapters::Filesystem::TicketDocument.new(content)
      ticket = document.to_model
      ticket.status = "closed"

      updated = document.apply(ticket)
      updated.should_not contain("assignee:")
      updated.should_not contain("tags:")
      updated.should_not contain("parent:")
      updated.should_not contain("external-ref:")
    end

    it "never rewrites the 'created' line, even when other fields change" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\nlinks: []\ncreated: 2024-01-01T00:00:00Z\npriority: 2\ntype: task\n---\n# Title\n\nBody\n"
      document = Tkx::Adapters::Filesystem::TicketDocument.new(content)
      ticket = document.to_model
      ticket.status = "closed"
      ticket.priority = "0"
      ticket.title = "New Title"

      updated = document.apply(ticket)
      updated.should contain("created: 2024-01-01T00:00:00Z")
      Tkx::Adapters::Filesystem::TicketDocument.new(updated).to_model.created.should eq("2024-01-01T00:00:00Z")
    end

    it "reproduces byte-identical text when nothing changed (idempotent apply)" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\nlinks: []\npriority: 2\nassignee: \ntags: []\nparent: \nexternal-ref: \ntype: task\n---\n# Title\n\nBody\n"
      document = Tkx::Adapters::Filesystem::TicketDocument.new(content)
      ticket = document.to_model

      document.apply(ticket).should eq(content)
    end

    it "persists title, body, deps, links, tags, and notes changes" do
      content = "---\nid: abc-1234\nstatus: open\ndeps: []\nlinks: []\ntags: []\n---\n# Old Title\n\nOld body\n"
      document = Tkx::Adapters::Filesystem::TicketDocument.new(content)
      ticket = document.to_model

      ticket.title = "New Title"
      ticket.body = "New body\n\n## Context\n\nMore detail"
      ticket.deps = ["dep-1"]
      ticket.links = ["link-1"]
      ticket.tags = ["ui"]
      ticket.add_note("First note", timestamp: "2024-01-01T00:00:00Z")

      reloaded = Tkx::Adapters::Filesystem::TicketDocument.new(document.apply(ticket)).to_model
      reloaded.title.should eq("New Title")
      reloaded.body.should eq("New body\n\n## Context\n\nMore detail")
      reloaded.deps.should eq(["dep-1"])
      reloaded.links.should eq(["link-1"])
      reloaded.tags.should eq(["ui"])
      reloaded.notes.size.should eq(1)
      reloaded.notes[0].body.should eq("First note")
    end
  end

  describe ".render" do
    it "builds a document whose model reflects the given options" do
      opts = Tkx::Ticket::Options.new
      opts.title = "New ticket"
      opts.description = "Some description"

      document = Tkx::Adapters::Filesystem::TicketDocument.render("abc-1234", "2024-01-01T00:00:00Z", opts)
      ticket = document.to_model

      ticket.id.should eq("abc-1234")
      ticket.status.should eq("open")
      ticket.title.should eq("New ticket")
      ticket.body.should eq("Some description")
    end

    it "defaults an empty title to 'Untitled'" do
      opts = Tkx::Ticket::Options.new
      document = Tkx::Adapters::Filesystem::TicketDocument.render("abc-1234", "2024-01-01T00:00:00Z", opts)
      document.to_model.title.should eq("Untitled")
    end
  end
end
