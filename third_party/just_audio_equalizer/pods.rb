# Use the app's MIT-licensed just_audio registrar to access AudioPlayer.player.
# All player and source implementations remain in the upstream pod.
def install_playback_equalizer(target)
  phase = target.source_build_phase
  registrar = phase.files.find { |file| file.file_ref.path.end_with?('JustAudioPlugin.m') }
  phase.remove_build_file(registrar)
  group = target.project.main_group.new_group('PlaybackEqualizer')
  %w[JustAudioPlugin.m PlaybackEqualizer.m].each do |name|
    phase.add_file_reference(group.new_file(File.join(__dir__, name)))
  end
end
