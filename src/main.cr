require "./tkx"

# Die quietly (like any well-behaved Unix tool) instead of raising when
# stdout is a pipe that closed early -- e.g. `tkx ls | head`.
Signal::PIPE.reset

exit Tkx::CLI.run(ARGV)
