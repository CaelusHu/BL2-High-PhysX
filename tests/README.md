# Installer sandbox

Build the player ZIP from the repository root. Supply a clean Steam loader from your own game backup.

~~~powershell
python scripts/build.py
$zip = '.\dist\BL2-High-PhysX-v1.1.0.zip'
Expand-Archive $zip .\dist\test
.\tests\Sandbox.ps1 -Package ".\dist\test\BL2-High-PhysX-v1.1.0" -CleanLoader 'D:\Original\PhysXLoader.dll'
~~~

The sandbox uses a temporary game directory. It checks conflicts, rollback, file verification and restore with missing, read-only and edited graphics settings.

It checks every thread-count boundary and detects changes to the generated `physx_par.txt` before restore.
