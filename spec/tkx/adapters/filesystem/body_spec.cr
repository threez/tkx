require "../../../spec_helper"

describe Tkx::Adapters::Filesystem::Body do
  describe "#full_body / #set_full_body" do
    it "spans every section, not just the untitled intro paragraph" do
      content = "---\nid: x\n---\n# Title\n\nIntro\n\n## Context\n\nMore detail\n\n## Design\n\nDo it\n"
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("Intro\n\n## Context\n\nMore detail\n\n## Design\n\nDo it")
    end

    it "excises the '## Notes' section when it's the last one" do
      content = "---\nid: x\n---\n# Title\n\n## Context\n\nDetail\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nA note\n"
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("## Context\n\nDetail")
    end

    it "keeps sections that come AFTER '## Notes' -- Notes isn't always last" do
      content = "---\nid: x\n---\n# Title\n\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nSome note text\n\n## Research Tasks\n\n1. Do the thing\n"
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("## Research Tasks\n\n1. Do the thing")
    end

    it "returns the whole tail when there is no '## Notes' section" do
      content = "---\nid: x\n---\n# Title\n\n## Context\n\nDetail\n\n## Design\n\nDo it\n"
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("## Context\n\nDetail\n\n## Design\n\nDo it")
    end

    it "returns an empty string when there is nothing but Notes" do
      content = "---\nid: x\n---\n# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nA note\n"
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("")
    end

    it "does not leak a note's own '## ' heading line into the body" do
      content = "---\nid: x\n---\n# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst note\n"
      note = Tkx::Ticket::Note.new("2024-01-02T00:00:00Z", "Some intro text\n\n## Something\n\nmore note text")

      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes([Tkx::Ticket::Note.new("2024-01-01T00:00:00Z", "First note"), note])

      Tkx::Adapters::Filesystem::Body.new(updated).full_body.should eq("")
    end

    it "replaces the whole body while preserving the Notes section untouched" do
      content = "---\nid: x\n---\n# Title\n\nOld\n\n## Design\n\nOld design\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nA note\n"
      updated = Tkx::Adapters::Filesystem::Body.new(content).set_full_body("New\n\n## Design\n\nNew design")

      Tkx::Adapters::Filesystem::Body.new(updated).full_body.should eq("New\n\n## Design\n\nNew design")
      updated.should contain("## Notes")
      updated.should contain("A note")
    end

    it "inserts a body into a ticket that had none, ahead of an existing Notes section" do
      content = "---\nid: x\n---\n# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nA note\n"
      updated = Tkx::Adapters::Filesystem::Body.new(content).set_full_body("Brand new body")

      Tkx::Adapters::Filesystem::Body.new(updated).full_body.should eq("Brand new body")
      updated.should contain("## Notes")
    end

    it "is a no-op when there is no title line to anchor against" do
      content = "---\nid: x\n---\n"
      Tkx::Adapters::Filesystem::Body.new(content).set_full_body("New text").should eq(content)
      Tkx::Adapters::Filesystem::Body.new(content).full_body.should eq("")
    end
  end

  describe "#set_title" do
    it "replaces the title line" do
      content = "---\nid: x\n---\n# Old Title\n\nBody\n"
      updated = Tkx::Adapters::Filesystem::Body.new(content).set_title("New Title")
      updated.should contain("# New Title")
      updated.should_not contain("# Old Title")
    end

    it "is a no-op when there is no title line" do
      content = "---\nid: x\n---\n"
      Tkx::Adapters::Filesystem::Body.new(content).set_title("New Title").should eq(content)
    end

    it "ignores '## ' headings when locating the title" do
      content = "---\nid: x\n---\n## Not the title\n# Real Title\n"
      updated = Tkx::Adapters::Filesystem::Body.new(content).set_title("Renamed")
      updated.should contain("## Not the title")
      updated.should contain("# Renamed")
      updated.should_not contain("# Real Title")
    end
  end

  describe ".render" do
    it "renders just the title line when description/design/acceptance are empty" do
      opts = Tkx::Ticket::Options.new
      Tkx::Adapters::Filesystem::Body.render("My Title", opts).should eq("# My Title\n")
    end

    it "adds the description paragraph when present" do
      opts = Tkx::Ticket::Options.new
      opts.description = "Some description"
      Tkx::Adapters::Filesystem::Body.render("Title", opts).should eq("# Title\n\nSome description\n")
    end

    it "adds a '## Design' section when design is present" do
      opts = Tkx::Ticket::Options.new
      opts.design = "Use microservices"
      Tkx::Adapters::Filesystem::Body.render("Title", opts).should eq("# Title\n\n## Design\n\nUse microservices\n")
    end

    it "adds a '## Acceptance Criteria' section when acceptance is present" do
      opts = Tkx::Ticket::Options.new
      opts.acceptance = "Should pass all tests"
      Tkx::Adapters::Filesystem::Body.render("Title", opts).should eq("# Title\n\n## Acceptance Criteria\n\nShould pass all tests\n")
    end

    it "orders description, then design, then acceptance when all are present" do
      opts = Tkx::Ticket::Options.new
      opts.description = "Desc"
      opts.design = "Design text"
      opts.acceptance = "Acceptance text"
      Tkx::Adapters::Filesystem::Body.render("Title", opts).should eq(
        "# Title\n\nDesc\n\n## Design\n\nDesign text\n\n## Acceptance Criteria\n\nAcceptance text\n"
      )
    end
  end
end
