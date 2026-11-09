<#
	encode_mp3.ps1
	Convierte un WAV a MP3 (192 kbps) con el transcodificador de Windows (WinRT), sin
	instalar nada. Lo usa el flujo de audio: assets/audio/ECHO_Musica.wav -> ECHO_Musica.mp3

	Uso: powershell -File tools/assets/encode_mp3.ps1 -Source <wav> -Target <mp3>
#>
param(
	[Parameter(Mandatory = $true)][string]$Source,
	[Parameter(Mandatory = $true)][string]$Target
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Transcoding.MediaTranscoder, Windows.Media.Transcoding, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media.MediaProperties, ContentType = WindowsRuntime]

$extensions = [System.WindowsRuntimeSystemExtensions].GetMethods()
$asTaskOperation = $extensions | Where-Object { $_.Name -eq "AsTask" -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTaskProgress = $extensions | Where-Object { $_.Name -eq "AsTask" -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' } | Select-Object -First 1

function Await($operation, [Type]$resultType) {
	$task = $asTaskOperation.MakeGenericMethod($resultType).Invoke($null, @($operation))
	$task.Wait(-1) | Out-Null
	return $task.Result
}

$Source = (Resolve-Path $Source).Path
$targetFolderPath = Split-Path -Parent ([System.IO.Path]::GetFullPath($Target))
$inputFile = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Source)) ([Windows.Storage.StorageFile])
$folder = Await ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync($targetFolderPath)) ([Windows.Storage.StorageFolder])
$outputFile = Await ($folder.CreateFileAsync((Split-Path -Leaf $Target), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])

$profile = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp3([Windows.Media.MediaProperties.AudioEncodingQuality]::High)
$transcoder = New-Object Windows.Media.Transcoding.MediaTranscoder
$prepared = Await ($transcoder.PrepareFileTranscodeAsync($inputFile, $outputFile, $profile)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
if (-not $prepared.CanTranscode) {
	throw "Windows no puede convertir este archivo: $($prepared.FailureReason)"
}
$task = $asTaskProgress.MakeGenericMethod([double]).Invoke($null, @($prepared.TranscodeAsync()))
$task.Wait(-1) | Out-Null
"{0}: {1:N1} MB" -f $Target, ((Get-Item $Target).Length / 1MB)
