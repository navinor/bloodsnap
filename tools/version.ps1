[regex]::Match((Get-Content -Raw "$PSScriptRoot\..\src\version.blood"), 'NUMBER: str = "(\d+\.\d+\.\d+)"').Groups[1].Value
