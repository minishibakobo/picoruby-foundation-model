MRuby::Gem::Specification.new('picoruby-foundation-model-example') do |spec|
  spec.license = 'MIT'
  spec.author  = 'bash0C7'
  spec.summary = 'Single-binary example for picoruby-foundation-model (app.rb embedded)'

  spec.add_dependency 'mruby-compiler'
  spec.add_dependency 'picoruby-mruby'
  spec.add_dependency 'mruby-io', gemdir: "#{MRUBY_ROOT}/mrbgems/picoruby-mruby/lib/mruby/mrbgems/mruby-io"
  # Also makes FoundationModel ready before app.rb runs
  spec.add_dependency 'picoruby-foundation-model'

  # The top-level code of mrblib/app.rb runs when the VM opens, so the binary needs no script file
  binname = 'picoruby-foundation-model-example'
  build.bins << binname

  src     = "#{dir}/tools/main/main.c"
  bin_obj = objfile(src.pathmap("#{build_dir}/tools/main/%n"))
  file bin_obj => ["#{MRUBY_ROOT}/include/picoruby.h", src] do
    cc.run bin_obj, src
  end

  file exefile("#{build.build_dir}/bin/#{binname}") => [bin_obj, build.libmruby_static] do |f|
    build.linker.run f.name, f.prerequisites
  end
end
