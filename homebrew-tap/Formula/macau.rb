class Macau < Formula
  desc "macOS-native scripting engine with 230+ built-in functions"
  homepage "https://github.com/AdrianSimionov/macau"
  url "https://github.com/AdrianSimionov/macau/archive/refs/heads/main.tar.gz"
  sha256 "SKIP"
  license "MIT"

  depends_on :macos

  def install
    system "make"
    bin.install "macau"
  end

  test do
    (testpath/"test.mcs").write <<~EOS
      ConsoleWrite("Hello from macau!" & @CRLF)
    EOS
    assert_match "Hello from macau!", shell_output("#{bin}/macau test.mcs")
  end
end
