provider "aws" {
  region = "ap-south-1"
}

# VPC Configuration
resource "aws_vpc" "main_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "trend-vpc" }
}

resource "aws_subnet" "public_subnet" {
  vpc_id                  = aws_vpc.main_vpc.id
  cidr_block              = "10.0.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = "ap-south-1a"
  tags                 = { Name = "trend-public-subnet" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main_vpc.id
  tags   = { Name = "trend-igw" }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main_vpc.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}

resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public_subnet.id
  route_table_id = aws_route_table.public_rt.id
}

# Security Group for Jenkins
resource "aws_security_group" "jenkins_sg" {
  name        = "jenkins-sg"
  vpc_id      = aws_vpc.main_vpc.id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# IAM Role for the Jenkins EC2 Instance
resource "aws_iam_role" "jenkins_eks_role" {
  name = "jenkins-eks-management-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "://amazonaws.com"
        }
      }
    ]
  })
}

# Attach AdministratorAccess for eksctl
resource "aws_iam_role_policy_attachment" "jenkins_admin_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
  role       = aws_iam_role.jenkins_eks_role.name
}

# IAM Instance Profile
resource "aws_iam_instance_profile" "jenkins_profile" {
  name = "jenkins-instance-profile"
  role = aws_iam_role.jenkins_eks_role.name
}


# EC2 Instance for Jenkins Master
resource "aws_instance" "jenkins_server" {
  ami                    = "ami-0d351f1b760a30161" 
  instance_type          = "t3.medium"
  subnet_id              = aws_subnet.public_subnet.id
  vpc_security_group_ids = [aws_security_group.jenkins_sg.id]
  key_name               = "mykey" 
  iam_instance_profile   = aws_iam_instance_profile.jenkins_profile.name


  user_data = <<-EOF
              #!/bin/bash
            sudo yum update -y
            #install java for Jenkins
            sudo yum install java-21-amazon-corretto -y
	      		sudo wget -O /etc/yum.repos.d/jenkins.repo     https://pkg.jenkins.io/rpm-stable/jenkins.repo
			      sudo rpm --import https://pkg.jenkins.io/rpm-stable/jenkins.io-2026.key
			      sudo yum upgrade
			      sudo yum install jenkins -y
			      sudo systemctl daemon-reload
			      sudo systemctl enable jenkins
			      sudo systemctl start Jenkins
			      # Install Docker
			      sudo yum install -y docker
			      sudo systemctl enable docker
			      sudo systemctl start docker

			      # Configure Docker permissions (Add jenkins and ec2-user to docker group)
			      sudo usermod -aG docker jenkins
			      sudo usermod -aG docker ec2-user

			      # Restart services to apply group/permission policies cleanly
			      sudo systemctl restart docker
			      sudo systemctl restart jenkins

            # Install Kubectl
            curl -LO "https://k8s.io(curl -L -s https://k8s.io)/bin/linux/amd64/kubectl"
            sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
            EOF

  tags = { Name = "Jenkins-Master" }
}

