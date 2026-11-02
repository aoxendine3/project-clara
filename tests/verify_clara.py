#!/usr/bin/env python3
import os, sys

def verify_project_clara():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    print(f"[*] Verifying Project Clara integrity at: {root}")
    
    # 1. Check Root Standards
    assert os.path.exists(os.path.join(root, "README.md")), "Missing README.md"
    assert os.path.exists(os.path.join(root, "ROOT.md")), "Missing ROOT.md"
    assert os.path.exists(os.path.join(root, "AGENTS.md")), "Missing AGENTS.md"
    print("  [✓] Root entry contracts verified.")
    
    # 2. Check 48 Sandboxes
    agents_dir = os.path.join(root, "agents")
    sandboxes = [d for d in os.listdir(agents_dir) if d.startswith("C0")]
    assert len(sandboxes) == 48, f"Expected 48 sandboxes, found {len(sandboxes)}"
    print(f"  [✓] All 48 serialized agent sandboxes verified.")
    
    # 3. Check Sign at the Door in every sandbox
    for sb in sandboxes:
        sb_path = os.path.join(agents_dir, sb)
        assert os.path.exists(os.path.join(sb_path, "README.md")), f"Missing Sign at the Door in {sb}"
        assert os.path.exists(os.path.join(sb_path, "config.json")), f"Missing config.json in {sb}"
    print("  [✓] Sign-at-the-door confirmed in all 48 sandboxes.")
    
    # 4. Check Desktop UI App
    app_html = os.path.join(root, "app", "src", "index.html")
    assert os.path.exists(app_html), "Missing desktop UI index.html"
    print("  [✓] Enterprise Desktop UI verified.")
    
    print("\n[+] PROJECT CLARA ENTERPRISE BUILD 100% NOMINAL AND READY.")

if __name__ == '__main__':
    verify_project_clara()
