MRuby::Build.new do |conf|
  toolchain :gcc
  conf.gembox 'default'
end
MRuby::CrossBuild.new('android-arm64') do |conf|
  toolchain :clang
  bin = File.join(ENV.fetch('ANDROID_NDK_HOME'),'toolchains/llvm/prebuilt/linux-x86_64/bin')
  conf.cc.command = File.join(bin,'aarch64-linux-android26-clang')
  conf.cxx.command = File.join(bin,'aarch64-linux-android26-clang++')
  conf.linker.command = conf.cc.command
  conf.archiver.command = File.join(bin,'llvm-ar')
  conf.cc.flags << '-fPIC'
  conf.cxx.flags << '-fPIC'
  conf.gembox 'default'
end
