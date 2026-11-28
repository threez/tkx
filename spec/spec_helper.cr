require "spec"
require "file_utils"
require "../src/tkx"

# Integration-test support: spawns the compiled `tkx` binary against
# throwaway ".tickets" directories, the same way the upstream project's
# behave suite drives the bash script.
module TkxSpec
  ROOT    = File.expand_path("..", __DIR__)
  BIN_DIR = File.join(ROOT, "bin")
  TKX     = File.join(BIN_DIR, "tkx")

  record Result, stdout : String, stderr : String, exit_code : Int32 do
    def success? : Bool
      exit_code == 0
    end
  end

  private def self.build! : Nil
    status = Process.run("shards", ["build"], chdir: ROOT,
      output: Process::Redirect::Inherit, error: Process::Redirect::Inherit)
    raise "shards build failed -- fix compile errors before running specs" unless status.success?
  end

  build!

  # Runs the main tkx binary with a clean, controlled environment: only
  # PATH (defaulted to include bin/) and whatever `env` supplies are visible.
  def self.run(args : Array(String), dir : String, env : Hash(String, String) = {} of String => String,
               stdin : String? = nil, bin : String = TKX) : Result
    out_io = IO::Memory.new
    err_io = IO::Memory.new

    full_env = {"PATH" => "#{BIN_DIR}:#{ENV["PATH"]?}"}
    env.each { |k, v| full_env[k] = v }

    input = stdin ? IO::Memory.new(stdin) : Process::Redirect::Close

    status = Process.run(bin, args,
      chdir: dir,
      env: full_env,
      clear_env: true,
      output: out_io,
      error: err_io,
      input: input)

    Result.new(out_io.to_s.strip, err_io.to_s.strip, status.exit_code)
  end

  def self.run(*args : String, dir : String, env : Hash(String, String) = {} of String => String,
               stdin : String? = nil, bin : String = TKX) : Result
    run(args.to_a, dir: dir, env: env, stdin: stdin, bin: bin)
  end

  def self.in_tmp_dir(& : String -> _)
    dir = File.join(Dir.tempdir, "tkx_spec_#{Random::Secure.hex(8)}")
    Dir.mkdir_p(dir)
    begin
      yield dir
    ensure
      FileUtils.rm_rf(dir)
    end
  end

  def self.tickets_dir(dir : String) : String
    File.join(dir, ".tickets")
  end

  def self.ticket_path(dir : String, id : String) : String
    File.join(tickets_dir(dir), "#{id}.md")
  end

  def self.ticket_content(dir : String, id : String) : String
    File.read(ticket_path(dir, id))
  end

  # Deliberately independent of Tkx::Frontmatter -- fixtures are built with
  # plain string/regex surgery so a bug in the library under test can't
  # silently cancel out against the fixture that feeds it.
  def self.create_ticket(dir : String, id : String, title : String,
                         priority : Int32 = 2, parent : String? = nil, status : String = "open",
                         created : String = "2024-01-01T00:00:00Z",
                         estimate : Int32? = nil, rank : Int32? = nil) : String
    Dir.mkdir_p(tickets_dir(dir))
    path = ticket_path(dir, id)

    content = String.build do |io|
      io << "---\n"
      io << "id: #{id}\n"
      io << "status: #{status}\n"
      io << "deps: []\n"
      io << "links: []\n"
      io << "created: #{created}\n"
      io << "type: task\n"
      io << "priority: #{priority}\n"
      io << "estimate: #{estimate}\n" if estimate
      io << "rank: #{rank}\n" if rank
      io << "parent: #{parent}\n" if parent
      io << "---\n"
      io << "# #{title}\n"
      io << "\n"
      io << "Description\n"
    end

    File.write(path, content)
    path
  end

  def self.set_status(dir : String, id : String, status : String) : Nil
    rewrite_line(dir, id, /^status: \S+/m, "status: #{status}")
  end

  def self.set_type(dir : String, id : String, type : String) : Nil
    rewrite_line(dir, id, /^type: \S+/m, "type: #{type}")
  end

  # Inserts an "assignee: ..." line right after "status:" -- create_ticket's
  # fixture has no assignee field of its own, unlike type (mirrors #set_tags).
  def self.set_assignee(dir : String, id : String, assignee : String) : Nil
    path = ticket_path(dir, id)
    content = File.read(path)
    line = "assignee: #{assignee}"

    updated = if content =~ /^assignee: .*$/m
                content.sub(/^assignee: .*$/m, line)
              else
                content.sub(/^(status: \S+)$/m) { "#{$1}\n#{line}" }
              end

    File.write(path, updated)
  end

  def self.add_dep(dir : String, id : String, dep_id : String) : Nil
    add_to_array_field(dir, id, "deps", dep_id)
  end

  # Inserts a "tags: [...]" line right after "status:" -- create_ticket's
  # fixture has no tags field of its own, unlike deps/links which are
  # always present (as "[]") for add_to_array_field to sub into.
  def self.set_tags(dir : String, id : String, tags : Array(String)) : Nil
    path = ticket_path(dir, id)
    content = File.read(path)
    line = "tags: [#{tags.join(", ")}]"

    updated = if content =~ /^tags: \[.*?\]$/m
                content.sub(/^tags: \[.*?\]$/m, line)
              else
                content.sub(/^(status: \S+)$/m) { "#{$1}\n#{line}" }
              end

    File.write(path, updated)
  end

  def self.link(dir : String, id : String, other_id : String) : Nil
    add_to_array_field(dir, id, "links", other_id)
    add_to_array_field(dir, other_id, "links", id)
  end

  def self.add_notes_section(dir : String, id : String) : Nil
    path = ticket_path(dir, id)
    content = File.read(path)
    File.write(path, content + "\n## Notes\n") unless content.includes?("## Notes")
  end

  private def self.add_to_array_field(dir : String, id : String, field : String, value : String) : Nil
    path = ticket_path(dir, id)
    content = File.read(path)

    updated = content.sub(/^#{field}: \[(.*?)\]/m) do
      items = $1.empty? ? [] of String : $1.split(',').map(&.strip)
      items << value unless items.includes?(value)
      "#{field}: [#{items.join(", ")}]"
    end

    File.write(path, updated)
  end

  private def self.rewrite_line(dir : String, id : String, pattern : Regex, replacement : String) : Nil
    path = ticket_path(dir, id)
    File.write(path, File.read(path).sub(pattern, replacement))
  end
end
