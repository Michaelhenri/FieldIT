@echo off
title FieldIT Portable Suite - Inicializador
color 0B
echo ===================================================
echo   Carregando FieldIT - Suporte Portatil Corporativo
echo ===================================================
echo.
:: Inicia o servidor PowerShell em segundo plano de forma oculta/limpa e abre o app
powershell -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0servidor.ps1"
exit