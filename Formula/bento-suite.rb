class BentoSuite < Formula
  desc "Bento Launcher and five independent macOS utilities with local MCP"
  homepage "https://github.com/benschreiberca/Bento"
  url "https://github.com/benschreiberca/Bento/releases/download/v2.4.9/Bento-2.4.9.tar.gz"
  version "2.4.9"
  sha256 "19472aff1f4d009bda4f59d4e9823a763b59fc8f5af4ace01b108424d5da95ce"
  license "MIT"

  depends_on xcode: :build
  depends_on macos: :sonoma

  def install
    ENV["CLANG_MODULE_CACHE_PATH"] = buildpath/".build/module-cache"
    system "/bin/zsh", "build-suite.sh"
    libexec.install Dir[".build/Bento Suite/*.app"]
    (bin/"bento-suite").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_libexec}/Bento Launcher.app" "$@"
    SH
  end

  def caveats
    <<~EOS
      Run bento-suite to open Bento Launcher. Keep all six apps together.
      Quit other copies before switching. Recheck macOS permissions after rebuilding.
      MCP is opt-in per app. BentoClip stores text locally until you delete it.
    EOS
  end

  test do
    %w[Bento BentoClean BentoBar BentoClip BentoSnap BentoPower].each do |name|
      display = (name == "Bento") ? "Bento Launcher" : name
      app = libexec/"#{display}.app"
      system "/usr/bin/codesign", "--verify", "--strict", "--deep", app
      bridge = app/"Contents/MacOS/#{name.downcase}-mcp"
      request = '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
      assert_match "#{name.downcase}_status", pipe_output("'#{bridge}'", request + "\n", 0)
    end
  end
end
