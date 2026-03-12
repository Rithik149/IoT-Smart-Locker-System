write-host "Configuring Windows Firewall for Smart Locker App..."

# Open TCP Port 3000 (Backend API)
New-NetFirewallRule -DisplayName "Smart Locker Backend (TCP 3000)" -Direction Inbound -LocalPort 3000 -Protocol TCP -Action Allow -Profile Any

# Open UDP Port 3001 (Service Discovery)
New-NetFirewallRule -DisplayName "Smart Locker Discovery (UDP 3001)" -Direction Inbound -LocalPort 3001 -Protocol UDP -Action Allow -Profile Any

write-host "---------------------------------------------------"
write-host "Firewall rules added successfully!"
write-host "Please restart your Node.js backend to ensure it binds correctly."
write-host "Press any key to exit..."
$x = $host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
