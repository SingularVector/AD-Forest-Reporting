# AD Forest Reporting

Generate a standalone HTML inventory of an Active Directory Domain Services forest with one PowerShell command. The report gives you a point-in-time view of sites, functional levels, FSMO role holders, domain controllers and global catalogs for a handover or migration.

## Run an inventory

For live collection, use Windows PowerShell 5.1 or PowerShell 7 on Windows with the RSAT ActiveDirectory module installed. Run with an account that can read the target forest and its domains. Supply a domain controller in the forest as the starting point.

```powershell
./Get-ADForestInventory.ps1 -Server dc01.example.test
```

Open `AD-Forest-Inventory.html` in a browser. It works offline and includes its styling. Select a domain heading to collapse or expand that domain. To choose another output location and save the underlying inventory as JSON in the same run:

```powershell
./Get-ADForestInventory.ps1 -Server dc01.example.test `
    -OutputPath ./forest.html -JsonPath ./forest.json
```

Paths are relative to the current directory. Use an existing parent directory. An existing output file at the selected path is overwritten.

The script stops if forest discovery fails. If a domain query fails, the script records the error in that domain's section and continues collecting the rest of the forest. Check coverage at the top before interpreting the observed controller and global catalog counts.

## Try it without Active Directory

The demo works in PowerShell on macOS, Linux and Windows without RSAT. It uses a synthetic two-domain forest with one unavailable domain so you can see how partial coverage appears.

```powershell
./Get-ADForestInventory.ps1 -Demo -OutputPath ./demo.html
```

## Design and scope

Collection and HTML rendering are functions inside the same script. Both the report and optional versioned JSON snapshot use the same data. The collector queries domain controllers once per domain. The inventory is read-only. Replication and DNS health checks are future work.
