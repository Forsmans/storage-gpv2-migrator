#!/usr/bin/env bash
az login

set -euo pipefail

subs=$(az account list --query "[].id" -o tsv)

echo "Found subscriptions:"

for sub in $subs; do
  echo "Switching to subscription: $sub"
  az account set --subscription "$sub"

  accounts=$(az graph query \
    --graph-query "
      Resources
      | where type == 'microsoft.storage/storageaccounts'
      | where kind == 'Storage'
      | where subscriptionId == '$sub'
      | extend
        sub = tostring(subscriptionId),
        rg  = tostring(resourceGroup),
        sa  = tostring(name)
      | project sub, rg, sa
    " \
    --query "data[][sub, rg, sa]" \
    -o tsv)

  if [[ -z "$accounts" ]]; then
    echo "No non-GPv2 accounts in subscription: $sub"
    continue
  fi

  while IFS=$'\t' read -r sub rg name; do
    echo "Upgrading Storage Account: $name in RG: $rg (Sub: $sub)"



    az storage account update \
      --name "$name" \
      --resource-group "$rg" \
      --set kind=StorageV2 \
      --access-tier Hot \
      --only-show-errors \
      --yes

    echo "SUCCESS: $name upgraded to GPv2"
  done <<< "$accounts"
done

echo "Upgrade script completed."
