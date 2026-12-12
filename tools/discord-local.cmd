@echo off
rem FMG Server Management - Discord add-on, LOCAL TEST RUN (test batch 3): runs the add-on's JAR on this PC.
rem Reads a hosted game's files in %USERPROFILE%\Zomboid and posts with %USERPROFILE%\.fmg-discord\config.json
rem (fill "test" there to send everything to a test channel). Remembers what it posted in posted.json next to it.
rem Close this window to stop. Don't enable the Discord add-on mod in the hosted game at the same time.
title FMG Discord add-on - LOCAL TEST
"%USERPROFILE%\tools\jdk25\bin\java.exe" -Djava.awt.headless=true -cp "%~dp0..\FMGServerManagementDiscord\42\media\java\FMGServerManagementDiscord.jar" fmg.smdiscord.LocalRun --art "%~dp0workbench\local-art\thunderdome.png"
pause
