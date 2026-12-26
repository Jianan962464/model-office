from pathlib import Path
p=Path("lib/screens/members.dart")
s=p.read_text().replace("CupertinoIcons.key","Icons.key")
p.write_text(s)
print("Fixed unsupported Cupertino key icon.")
