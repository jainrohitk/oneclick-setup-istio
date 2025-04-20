# Refer to: https://learn.microsoft.com/en-us/azure/aks/istio-deploy-addon

# Note: You need to change istio revision number in the enable sidecar injection section. Refer line # 28

# Set the following environment variables
export CLUSTER=istio
export RESOURCE_GROUP=istio
export LOCATION=eastus

# Enable istio on existing AKS cluster
az aks mesh enable --resource-group ${RESOURCE_GROUP} --name ${CLUSTER}

Or
# Enable istio during the AKS cluster creation
az group create --name ${RESOURCE_GROUP} --location ${LOCATION}
az aks create --resource-group ${RESOURCE_GROUP} --name ${CLUSTER} --enable-asm --generate-ssh-keys

# Verify the installation
az aks show --resource-group ${RESOURCE_GROUP} --name ${CLUSTER}  --query 'serviceMeshProfile.mode'
kubectl get pods -n aks-istio-system

# NAME                               READY   STATUS    RESTARTS   AGE
# istiod-asm-1-24-797698bfd6-5svfp   1/1     Running   0          108m
# istiod-asm-1-24-797698bfd6-vdrgv   1/1     Running   0          109m

# Enable sidecar injection
kubectl create namespace ns1
kubectl label namespace ns1 istio.io/rev=asm-X-Y   # Note the X and Y are the istio revision numbers. refer outpur from previous command.


# Enable the external istio ingress gateway
az aks mesh enable-ingress-gateway --resource-group $RESOURCE_GROUP --name $CLUSTER --ingress-gateway-type external

# Verify the external ingress installation
kubectl get svc -n aks-istio-ingress

# let's replace some variables. (This is required since we are using common files used for multiple scenarios)
sed -i '/istio/s/ ingress / aks-istio-ingressgateway-external/' istio/istio-gateway.yaml
sed -i '/istio/s/ ingressgateway/ aks-istio-ingressgateway-external/' istio/istio-gateway.yaml
sed -i '/namespace/s/ istio-system/ aks-istio-system/' istio/istio-gateway.yaml
sed -i '/my-gateway/s/ istio-system/ aks-istio-system/' istio/istio-vs.yaml

# Access your application using below URL:
  # http://<EXTERNAL-IP>/ 
  # where <EXTERNAL-IP> is the external IP of the ingress gateway service.

  # Use the following command to get the external IP of the ingress gateway service:
  EXTERNALIP=`kubectl -n aks-istio-ingress get svc aks-istio-ingressgateway-external -o jsonpath='{.status.loadBalancer.ingress[0].ip}'`
  echo "External IP: $EXTERNALIP"

  # Let's put some test requests to the application:
  watch -n0.5 curl http://$EXTERNALIP>/

  # or use a for loop instead
  for _ in {1..200}; do
    curl http://$EXTERNALIP
  done

# Note: istio addons installation is not required for managed istio on AKS explicitly.