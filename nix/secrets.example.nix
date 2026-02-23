# Agenix Secrets Configuration
# 
# This file defines which age keys can decrypt which secrets.
# Copy to secrets/secrets.nix and customize.
#
# Setup steps:
# 1. Generate an age key: age-keygen -o ~/.config/agenix/key.txt
# 2. Get your public key: age-keygen -y ~/.config/agenix/key.txt
# 3. Add the public key below
# 4. Create and encrypt secrets:
#    cd secrets
#    agenix -e discord-token.age
#    agenix -e anthropic-key.age

let
  # User keys (for decryption on your machines)
  user-elliot = "age1xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
  
  # System keys (for decryption on deployed systems)
  # Get with: ssh-keyscan hostname | ssh-to-age
  zeroclaw-host = "age1xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
  
  # Key groups
  allUsers = [ user-elliot ];
  allSystems = [ zeroclaw-host ];
  all = allUsers ++ allSystems;
in
{
  # Discord bot token
  "discord-token.age".publicKeys = all;
  
  # Anthropic API key
  "anthropic-key.age".publicKeys = all;
  
  # Add more secrets as needed:
  # "openai-key.age".publicKeys = all;
  # "deepseek-key.age".publicKeys = all;
}
